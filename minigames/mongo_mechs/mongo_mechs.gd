extends Minigame
## Mongo-Mechs: Erst baut sich jeder in BUILD_TIME Sekunden einen Riesenroboter aus vier Teilen
## (Beine, Arm, Waffe, Modul; je Platz drei zufällige Teile aus mech_parts.gd), dann kämpfen alle
## FIGHT_TIME Sekunden in einer Arena, jeder gegen jeden (oder Team gegen Team). Die Spielfigur
## sitzt oben im offenen Cockpit ihres Mechs.
##
## Wertung: Punkte = verursachter Schaden + KILL_BONUS je Abschuss + 1 je überlebter Sekunde (wer bis
## zum Schluss steht, bekommt die volle Kampfzeit). Daraus macht das Framework die Plätze.
##
## Netz wie in Lasertag/Mongo-Panzer (Hybrid): Laufen ist client-autoritativ (AvatarSync, fremde Mechs
## per Netz-Sync vorhergesagt). Schüsse gehören dem Server: Er prüft jeden Schuss (Abklingzeit, Ort),
## rechnet die Flugbahn und Treffer mit den neuesten gemeldeten Positionen und schickt Schuss, Treffer,
## Lebenspunkte und Abschuss an alle. Die Flugbahn bis zur Wand rechnet jeder selbst
## (MechParts.flight_time), der eigene Schuss erscheint sofort und wird mit der Kennung des Servers
## übernommen. Nahkampf (Hammer, Boxarm) prüft der Server ebenso. Auch die Module (Kuppel, Schockwelle, Drohne,
## Minen, Überladung) wirken nur auf dem Server; Wirkung und Bilder dazu stehen in mech_modules.gd.

const Teams := preload("res://core/teams.gd")
const Parts := preload("res://minigames/mongo_mechs/mech_parts.gd")
const MechLook := preload("res://minigames/mongo_mechs/mech_look.gd")
const Explosion := preload("res://core/explosion.gd")
const Modules := preload("res://minigames/mongo_mechs/mech_modules.gd")
const GameHelp := preload("res://minigames/shared/game_help.gd")
const PadPlay := preload("res://minigames/shared/pad_play.gd")
const MenuPad := preload("res://ui/menu_pad.gd")

const BUILD_TIME := 30.0
const FIGHT_TIME := 90.0
const END_TIME := 4.0
## Wenn alle fertig gebaut haben, geht es nach so vielen Sekunden los.
const READY_WAIT := 2.0
## Steht nur noch eine Gruppe, endet der Kampf nach so vielen Sekunden.
const DECIDED_WAIT := 1.5
const KILL_BONUS := 30.0

const WALL_HEIGHT := 4.0
## Weicher Mindestabstand zwischen zwei Mechs.
const BODY_DISTANCE := 2.6
## Weg am Stück über das Lauftempo hinaus (Düsenarm 17 m/s, Hammer), siehe AvatarSync.limit_movement
const MOVE_EXTRA := 10.0
## So weit darf der Abschussort von der gemeldeten Position abweichen (m).
const ORIGIN_SLACK := 4.0
## So oft schickt der Server reparierte Lebenspunkte (s).
const HP_SEND := 0.25

## Führung für Neulinge: Beim Bauen führt der eigene Mech jedes angeklickte Teil vor und nennt die Taste, im Kampf stehen die Tasten da,
## bis jede einmal benutzt ist. Dann gemerkt.
const KEYS_KEY := "mongo_mechs_tasten"
const DEMO_TIME := 2.2
## Hinweis zum Vorführen beim ersten Bauen, mit Maus bzw. Controller
const PICK_HINT := "Klick ein Teil an: Dein Mech führt es vor!" # loc
const PICK_HINT_PAD := "Wähl ein Teil: Dein Mech führt es vor!" # loc
## Kennungen der Geschosse beim Vorführen (weit weg von denen der Schüsse)
const DEMO_SHOT := -900000000

enum State { WAITING, BUILD, FIGHT, END, DONE }

@onready var _avatars: AvatarSync = $Avatars
@onready var _arena: Node3D = $Arena
@onready var _effects: Node3D = $Effects
@onready var _hud: Control = %Hud

var _state := State.WAITING
var _half := Parts.ARENA_BASE
## Wände und Deckungen (Weltkoordinaten), auf allen Rechnern gleich
var _obstacles: Array = []
## Startplätze: Spieler -> [Position, Blickrichtung]
var _spawns: Dictionary = {}
## Teile zur Auswahl in dieser Partie: Platz -> [Kennungen]
var _options: Dictionary = {}
## Spieler -> { "legs", "arm", "weapon" }
var _loadouts: Dictionary = {}
var _ready_ids: Array = []
var _alive: Array[int] = []
var _hp: Dictionary = {}
var _max_hp: Dictionary = {}
## Spieler -> Punkte (Server rechnet, Clients zeigen mit)
var _score: Dictionary = {}
var _kills: Dictionary = {}
var _damage_done: Dictionary = {}
var _time_left := 0.0
## Fliegende Geschosse zum Zeigen: Kennung (eigene vorläufig negativ) -> { "owner", "weapon",
## "origin", "vel", "age", "end", "node" }
var _shots: Dictionary = {}

# Lokal
var _camera: ThirdPersonCamera
var _looks: Dictionary = {} # Spieler -> MechLook
var _hp_tags: Dictionary = {} # Spieler -> Label3D
var _fire_cooldown := 0.0
var _arm_cooldown := 0.0
var _seq := 0
var _spectate_index := 0
var _build_panel: PanelContainer
var _option_buttons: Dictionary = {} # "slot:id" -> Button
var _ready_button: Button
var _stats_label: Label
var _status_label: Label
var _center_label: Label
var _hint_label: Label
var _score_label: Label
var _hp_label: Label
var _cooldown_label: Label
var _crosshair: Label
var _feed: VBoxContainer
var _hit_flash := 0.0
var _modules: Modules
var _help: CanvasLayer
var _new_here := false # hat noch nicht jede Taste seines Mechs benutzt
var _used: Dictionary = {} # Aktion -> true: in diesem Kampf schon benutzt
var _demo_text := "" # was gerade vorgeführt wird
var _demo_legs := 0.0 # so lange laufen die Beine noch auf der Stelle
var _demo_shots := 0

# Nur Server
var _timer := 0.0
var _fight_time := 0.0
var _shot_id := 0
## Kennung -> { "owner", "origin", "vel", "born", "end", "prev", "damage", "splash" }
var _server_shots: Dictionary = {}
var _last_hit_at: Dictionary = {} # Spieler -> _fight_time des letzten Treffers
var _died_at: Dictionary = {} # Spieler -> _fight_time des Ausscheidens
var _hp_dirty: Dictionary = {}
var _hp_send := 0.0

# Nur Testbots
const BOT_TURN := 16.0 # so schnell dreht der Oberkörper zum Ziel (Anteil je Sekunde)
const BOT_AIMED := 1.2 # erst schießen, wenn er grob (rad) hinzeigt; das kostet ihn höchstens ein paar Bilder
const BOT_KEEP := 0.5 # ein anderer Gegner muss so viele Meter näher sein, damit der Bot umschwenkt
var _bot_target_id := -1
var _bot_build_wait := 2.0
var _bot_strafe := 1.0
var _bot_strafe_wait := 1.0
var _bot_arm_wait := 3.0


# --- Lebenszyklus ------------------------------------------------------------------

func setup(p_players: Array[int], _p_teams: Array) -> void:
	_half = Parts.arena_half(p_players.size())
	_modules = Modules.new()
	_modules.name = "Module" # gleicher Pfad auf allen Rechnern (RPCs)
	_modules.game = self
	add_child(_modules)
	_build_arena()
	_spawns = choose_spawns(p_players)
	var positions: Array[Vector3] = []
	var facings: Array[float] = []
	for id in p_players:
		positions.append(_spawns[id][0])
		facings.append(_spawns[id][1])
		_score[id] = 0.0
		_kills[id] = 0
		_damage_done[id] = 0.0
		_hp[id] = Parts.BASE_HP
		_max_hp[id] = Parts.BASE_HP
	_alive = p_players.duplicate()
	_avatars.spawn(p_players, positions, facings)
	# Netz-Sync: fremde Mechs beim Spieler vorhersagen (Standard Hybrid wie Lasertag); Treffer prüft der Server
	_avatars.use_remote_motion("mongo_mechs")
	_avatars.limit_movement(_top_speed, MOVE_EXTRA)
	for id in p_players:
		var avatar := _avatars.get_avatar(id)
		_add_mech_body(avatar)
		avatar.forced_anim = "sit"
		avatar.step_sound = "schritt_dumpf"
		avatar.step_volume_db = -4.0
	var own := _avatars.local_avatar
	if own and own.bot:
		own.bot_brain = _bot_brain
	_help = GameHelp.make(self, "mongo_mechs")
	_help.step_bottom = 76.0 # beim Bauen unter der Auswahl
	PadPlay.make(self)
	_new_here = own != null and not own.bot and GameHelp.is_new(KEYS_KEY)
	if not NetworkManager.is_dedicated_server():
		for id in p_players:
			var look := MechLook.new()
			look.scale = Vector3.ONE * Parts.SCALE
			_avatars.get_avatar(id).add_child(look)
			_looks[id] = look
			_add_hp_tag(id)
		_camera = ThirdPersonCamera.new()
		_camera.distance = 10.0
		_camera.height = 3.2
		_camera.pitch = -0.32
		_camera.pitch_max = 0.25
		add_child(_camera)
		_camera.set_process_unhandled_input(false) # beim Bauen bleibt die Maus frei
		if own:
			_camera.target = own
			_camera.yaw = own.facing + PI * 0.85 # schräg von vorn auf den eigenen Mech
		elif not p_players.is_empty():
			_camera.target = _avatars.get_avatar(p_players[0])
		_camera.snap_to_target()
		_build_hud()


func start() -> void:
	if is_server():
		_start_build()


func on_player_left(id: int) -> void:
	if _alive.has(id) and _state == State.FIGHT:
		_eliminate(id, -1, Loc.msg("%s hat das Spiel verlassen", [get_player_name(id)]))
	_alive.erase(id)
	_ready_ids.erase(id)
	rpc_clients(&"_rpc_player_left", id)
	_on_player_left(id)
	if _state == State.BUILD and _all_ready():
		_timer = minf(_timer, READY_WAIT)


func force_finish() -> void:
	_finish_game()


func _process(delta: float) -> void:
	if _state == State.BUILD or _state == State.FIGHT:
		_time_left = maxf(0.0, _time_left - delta)
	if _camera:
		_update_camera(delta)
		_update_looks(delta)
		_update_hud()
		_update_guide()
	if is_server() and GameManager.phase == GameManager.Phase.PLAYING and _state != State.DONE \
			and _state != State.WAITING:
		_timer -= delta
		if _state == State.FIGHT:
			_server_fight_tick(delta)
		if _timer <= 0.0:
			match _state:
				State.BUILD:
					_begin_fight()
				State.FIGHT:
					_end_fight()
				State.END:
					_finish_game()


func _physics_process(delta: float) -> void:
	_step_shots(delta)
	if is_server() and _state == State.FIGHT:
		_server_shots_tick()
	_local_tick(delta)


# --- Gruppen (Spieler solo, Teams im Team-Modus) -----------------------------------

func _group_of(id: int) -> int:
	return get_team_of(id) if is_team_mode() else id


func _alive_groups() -> Array:
	var result: Array = []
	for id in _alive:
		var group := _group_of(id)
		if not result.has(group):
			result.append(group)
	return result


func _group_name(group: int) -> String:
	return Teams.team_name(group) if is_team_mode() else get_player_name(group)


func _same_team(a: int, b: int) -> bool:
	return is_team_mode() and get_team_of(a) == get_team_of(b)


func _is_decided() -> bool:
	return _alive.is_empty() or (_alive_groups().size() <= 1 and players.size() > 1)


func _all_ready() -> bool:
	for id in players:
		if NetworkManager.players.has(id) and not _ready_ids.has(id):
			return false
	return true


# --- Startplätze und Arena ---------------------------------------------------------

## Startplätze auf einem Kreis um die Mitte, Blick zur Mitte. Teams stehen beieinander.
## Auf allen Rechnern gleich (nur aus der Reihenfolge der Spieler). Ergebnis: id -> [Position, Blick]
func choose_spawns(ids: Array[int]) -> Dictionary:
	var order: Array[int] = []
	if is_team_mode():
		for team: Array in teams:
			for id: int in team:
				if ids.has(id):
					order.append(id)
	for id in ids:
		if not order.has(id):
			order.append(id)
	var result := {}
	var radius := _half * 0.8
	for i in order.size():
		var angle := PI * 0.25 + TAU * i / maxi(1, order.size())
		var pos := Vector3(cos(angle) * radius, 0.05, sin(angle) * radius)
		result[order[i]] = [pos, atan2(pos.x, pos.z)]
	return result


## Betonboden, Mauern ringsum, Deckungen aus Containern und Säulen. Auf allen Rechnern gleich.
func _build_arena() -> void:
	var floor_mat := SurfaceMaterial.make(Color(0.42, 0.42, 0.4), SurfaceMaterial.Kind.STONE)
	var wall_mat := SurfaceMaterial.make(Color(0.5, 0.48, 0.45), SurfaceMaterial.Kind.STONE)
	var size := _half * 2.0
	_add_solid(Vector3(size + 4.0, 1.0, size + 4.0), Vector3(0, -0.5, 0), floor_mat, true)
	_obstacles.clear() # Geschosse fliegen waagerecht über dem Boden, er zählt nicht als Hindernis
	for side in 4:
		var long := size + 2.0
		var center := Vector3(0, WALL_HEIGHT / 2.0, _half + 0.5).rotated(Vector3.UP, side * PI / 2.0)
		var extent := Vector3(long, WALL_HEIGHT, 1.0) if side % 2 == 0 else Vector3(1.0, WALL_HEIGHT, long)
		_add_solid(extent, center, wall_mat, true)
	if not NetworkManager.is_dedicated_server():
		_build_decor()
	# Deckung: großer Block in der Mitte, ein Ring aus Containern und Säulen, Säulen in den Ecken
	var container_colors := [Color(0.7, 0.25, 0.18), Color(0.2, 0.42, 0.62), Color(0.3, 0.55, 0.3), Color(0.8, 0.6, 0.15)]
	_add_solid(Vector3(3.2, 3.4, 3.2), Vector3(0, 1.7, 0), wall_mat, true)
	var ring := _half * 0.45
	for i in 6:
		var angle := TAU * i / 6.0
		var center := Vector3(cos(angle) * ring, 0, sin(angle) * ring)
		if i % 2 == 0:
			# Container quer zur Mitte
			_add_solid(Vector3(4.2, 2.8, 2.0), center + Vector3(0, 1.4, 0),
					SurfaceMaterial.make(container_colors[i / 2 % container_colors.size()], SurfaceMaterial.Kind.PLASTER), false)
		else:
			_add_solid(Vector3(1.6, 3.6, 1.6), center + Vector3(0, 1.8, 0), wall_mat, true)
	# Zweiter Ring für größere Runden: zwischen den Startplätzen, abwechselnd Container, Doppelsäule und Kistenstapel
	if players.size() >= 5:
		for i in players.size():
			var angle := PI * 0.25 + TAU * (i + 0.5) / players.size()
			var center := Vector3(cos(angle) * _half * 0.7, 0, sin(angle) * _half * 0.7)
			match i % 3:
				0:
					var along_x := absf(sin(angle)) > 0.7
					_add_solid(Vector3(4.2, 2.8, 2.0) if along_x else Vector3(2.0, 2.8, 4.2), center + Vector3(0, 1.4, 0),
							SurfaceMaterial.make(container_colors[(i / 3 + 1) % 4], SurfaceMaterial.Kind.PLASTER), false)
				1:
					_add_solid(Vector3(1.4, 4.0, 1.4), center + Vector3(0, 2.0, 0), wall_mat, true)
				2:
					var crate := SurfaceMaterial.make(Color(0.62, 0.45, 0.27), SurfaceMaterial.Kind.WOOD)
					_add_solid(Vector3(2.4, 2.9, 2.4), center + Vector3(0, 1.45, 0), crate, true)
	for corner: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
		_add_solid(Vector3(2.0, 3.0, 2.0), Vector3(corner.x * _half * 0.68, 1.5, corner.y * _half * 0.68),
				SurfaceMaterial.make(container_colors[3], SurfaceMaterial.Kind.PLASTER), false)


## Quader mit Kollision; zählt als Hindernis für Geschosse. Container bekommen Streifen.
func _add_solid(size: Vector3, center: Vector3, mat: Material, plain: bool) -> Node3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = center
	var shape := BoxShape3D.new()
	shape.size = size
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)
	if not NetworkManager.is_dedicated_server():
		var mesh := BoxMesh.new()
		mesh.size = size
		var node := MeshInstance3D.new()
		node.mesh = mesh
		node.material_override = mat
		body.add_child(node)
		if not plain and size.y > 2.0 and size.x > 1.5:
			# Rippen wie bei einem Container
			var rib_mat := SurfaceMaterial.make(Color(0.2, 0.2, 0.2), SurfaceMaterial.Kind.STONE)
			var long := size.x >= size.z
			var count := int((size.x if long else size.z) / 0.7)
			for i in count:
				var along := -0.5 * (size.x if long else size.z) + (i + 0.5) * 0.7
				var rib := MeshInstance3D.new()
				var rib_mesh := BoxMesh.new()
				rib_mesh.size = Vector3(0.08, size.y * 0.92, size.z + 0.04) if long else Vector3(size.x + 0.04, size.y * 0.92, 0.08)
				rib.mesh = rib_mesh
				rib.material_override = rib_mat
				rib.position = Vector3(along, 0, 0) if long else Vector3(0, 0, along)
				body.add_child(rib)
	_arena.add_child(body)
	_obstacles.append(AABB(center - size / 2.0, size))
	return body


## Nur Optik: Warnstreifen am Mauerfuß, Bodenmarkierungen, Flutlichtmasten draußen.
func _build_decor() -> void:
	var yellow := _plain_mat(Color(0.95, 0.75, 0.1))
	var dark := _plain_mat(Color(0.12, 0.12, 0.12))
	var size := _half * 2.0
	var stripes := int(size / 1.2)
	for side in 4:
		var turn := Basis(Vector3.UP, side * PI / 2.0)
		for i in stripes:
			var along := -_half + (i + 0.5) * size / stripes
			var stripe := _decor_box(Vector3(size / stripes, 0.5, 0.06), turn * Vector3(along, 0.25, _half - 0.02),
					yellow if i % 2 == 0 else dark)
			stripe.rotation.y = side * PI / 2.0
	# Kreis aus Bodenplatten um die Mitte und ein Gitter aus Fugen
	var line := _plain_mat(Color(0.32, 0.32, 0.31))
	var step := 4.0
	var count := int(size / step)
	for i in range(1, count):
		var offset := -_half + i * step
		_decor_box(Vector3(size, 0.02, 0.08), Vector3(0, 0.01, offset), line)
		_decor_box(Vector3(0.08, 0.02, size), Vector3(offset, 0.01, 0), line)
	for i in 24:
		var angle := TAU * i / 24.0
		var r := _half * 0.8
		_decor_box(Vector3(0.5, 0.03, 0.5), Vector3(cos(angle) * r, 0.015, sin(angle) * r), yellow if i % 2 == 0 else dark)
	# Flutlichtmasten außerhalb der Mauern
	var lamp := _plain_mat(Color(2.4, 2.3, 1.9))
	var pole := _plain_mat(Color(0.3, 0.3, 0.32))
	for corner: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
		var base := Vector3(corner.x * (_half + 3.0), 0, corner.y * (_half + 3.0))
		_decor_box(Vector3(0.4, 14.0, 0.4), base + Vector3(0, 7.0, 0), pole)
		var head := _decor_box(Vector3(2.4, 0.8, 0.4), base + Vector3(0, 14.2, 0), lamp)
		head.look_at_from_position(head.position, Vector3(0, 0, 0), Vector3.UP)
	# Draußen: weiter Platz mit ein paar Hallen
	var ground := _plain_mat(Color(0.34, 0.36, 0.3))
	_decor_box(Vector3(300, 0.5, 300), Vector3(0, -0.3, 0), ground)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2122
	var hall := SurfaceMaterial.make(Color(0.55, 0.56, 0.6), SurfaceMaterial.Kind.PLASTER)
	for i in 14:
		var angle := TAU * i / 14.0 + rng.randf_range(-0.1, 0.1)
		var distance := rng.randf_range(_half + 18.0, _half + 60.0)
		var height := rng.randf_range(6.0, 16.0)
		var box := _decor_box(Vector3(rng.randf_range(10, 22), height, rng.randf_range(10, 18)),
				Vector3(cos(angle) * distance, height / 2.0, sin(angle) * distance), hall)
		box.rotation.y = rng.randf() * PI


func _decor_box(size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.position = pos
	_arena.add_child(node)
	return node


func _plain_mat(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.9
	return mat


## Breiterer Körper für die Kollision mit Mauern (Spieler kollidieren nicht miteinander).
func _add_mech_body(avatar: PlayerAvatar) -> void:
	var shape := CylinderShape3D.new()
	shape.radius = 1.1
	shape.height = 1.8
	var col := CollisionShape3D.new()
	col.name = "MechBody"
	col.shape = shape
	col.position.y = 1.3
	avatar.add_child(col)


# --- Server: Ablauf ----------------------------------------------------------------

## So schnell kommt ein Mech höchstens voran: Beine, Turbo, dazu 3 m/s für Düsenarm, Stöße und Auseinanderschieben.
func _top_speed(id: int) -> float:
	return PlayerAvatar.SPEED * float(Parts.stats(_loadouts.get(id, {}))["speed"]) * Parts.TURBO_SPEED + 3.0


func _start_build() -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var options := Parts.pick_options(rng.randi())
	var loadouts := {}
	for id in players:
		loadouts[id] = Parts.random_loadout(options, rng)
	_timer = BUILD_TIME
	var data := { "options": options, "loadouts": loadouts }
	NetworkManager.log_info("Mongo-Mechs: Teile %s" % str(options))
	_on_build(data)
	rpc_clients(&"_rpc_build", data)


## Spieler wählt ein Teil.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_choose(slot: String, part_id: String) -> void:
	if is_server():
		_server_choose(get_sender_id(), slot, part_id)


func _server_choose(id: int, slot: String, part_id: String) -> void:
	if _state != State.BUILD or _ready_ids.has(id):
		return
	if not players.has(id) or not Parts.is_valid_choice(_options, slot, part_id):
		return
	var loadout: Dictionary = _loadouts.get(id, {}).duplicate()
	loadout[slot] = part_id
	_on_loadout(id, loadout)
	rpc_clients(&"_rpc_loadout", id, loadout)


## Spieler ist mit Bauen fertig.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_ready() -> void:
	if is_server():
		_server_ready(get_sender_id())


func _server_ready(id: int) -> void:
	if _state != State.BUILD or not players.has(id) or _ready_ids.has(id):
		return
	_ready_ids.append(id)
	rpc_clients(&"_rpc_ready_list", _ready_ids)
	if _all_ready():
		_timer = minf(_timer, READY_WAIT)


func _begin_fight() -> void:
	_timer = FIGHT_TIME
	_fight_time = 0.0
	_alive.clear()
	for id in players:
		if NetworkManager.players.has(id):
			_alive.append(id)
	var data := { "loadouts": _loadouts.duplicate(true), "alive": _alive.duplicate() }
	for id in players:
		NetworkManager.log_info("Mongo-Mechs: %s baut %s" % [get_player_name(id), str(_loadouts.get(id, {}))])
	_on_fight(data)
	rpc_clients(&"_rpc_fight", data)


func _server_fight_tick(delta: float) -> void:
	_fight_time += delta
	_modules.server_tick()
	# Reparaturarm
	for id in _alive:
		var regen: float = Parts.stats(_loadouts.get(id, {}))["regen"]
		var limit := float(_max_hp[id]) * Parts.REGEN_LIMIT
		if regen <= 0.0 or float(_hp[id]) >= limit:
			continue
		if _fight_time - float(_last_hit_at.get(id, -100.0)) < Parts.REGEN_DELAY:
			continue
		_hp[id] = minf(limit, float(_hp[id]) + regen * delta)
		_hp_dirty[id] = true
	_hp_send -= delta
	if _hp_send <= 0.0 and not _hp_dirty.is_empty():
		_hp_send = HP_SEND
		var states := {}
		for id: int in _hp_dirty:
			states[id] = _hp.get(id, 0.0)
		_hp_dirty.clear()
		rpc_clients(&"_rpc_hp", states)
	if _is_decided():
		_timer = minf(_timer, DECIDED_WAIT)


## Schütze meldet einen Schuss: von origin in Richtung yaw (waagerecht).
@rpc("any_peer", "call_remote", "reliable")
func _rpc_fire(seq: int, origin: Vector3, yaw: float) -> void:
	if is_server():
		_server_fire(get_sender_id(), seq, origin, yaw)


func _server_fire(shooter: int, seq: int, origin: Vector3, yaw: float) -> void:
	if _state != State.FIGHT or not _alive.has(shooter) or not origin.is_finite() or not is_finite(yaw):
		return
	var stats := Parts.stats(_loadouts.get(shooter, {}))
	var weapon: Dictionary = stats["weapon"]
	if weapon["melee"]:
		return
	var pos := _avatars.get_raw_position(shooter)
	if Vector2(pos.x - origin.x, pos.z - origin.z).length() > ORIGIN_SLACK or absf(origin.y - pos.y - float(stats["muzzle"])) > 1.5:
		return
	# Etwas Spielraum für schwankende Laufzeiten
	if not NetworkManager.allow_request(shooter, "fire", int(float(stats["cooldown"]) * 750.0 / _modules.fire_factor(shooter))):
		return
	var weapon_id: String = _loadouts[shooter]["weapon"]
	var first := _shot_id + 1
	for pellet_yaw in Parts.pellet_yaws(weapon_id, yaw, seq):
		_shot_id += 1
		var vel := Parts.forward(pellet_yaw) * float(weapon["speed"])
		_server_shots[_shot_id] = { "owner": shooter, "origin": origin, "vel": vel, "born": _fight_time,
				"end": Parts.flight_time(origin, vel, weapon["reach"], _obstacles), "prev": 0.0,
				"damage": weapon["damage"], "splash": weapon["splash"] }
	_on_shots(first, shooter, seq, weapon_id, origin, yaw)
	rpc_clients(&"_rpc_shots", first, shooter, seq, weapon_id, origin, yaw)


## Server: Geschosse ein Stück weiter, Treffer an Mechs (neueste gemeldete Positionen).
func _server_shots_tick() -> void:
	for key: int in _server_shots.keys():
		if not _server_shots.has(key):
			continue
		var shot: Dictionary = _server_shots[key]
		var t0: float = shot["prev"]
		var t1 := minf(_fight_time - float(shot["born"]), float(shot["end"]))
		shot["prev"] = t1
		var a: Vector3 = shot["origin"] + shot["vel"] * t0
		var b: Vector3 = shot["origin"] + shot["vel"] * t1
		var owner: int = shot["owner"]
		var victim := -1
		var best := INF
		for id in _alive:
			if id == owner or _same_team(id, owner):
				continue
			var f := Parts.hits_mech(a, b, _avatars.get_raw_position(id), float(Parts.stats(_loadouts.get(id, {}))["top"]))
			if f >= 0.0 and f < best:
				best = f
				victim = id
		if victim >= 0:
			var at := a.lerp(b, best)
			_server_shots.erase(key)
			_on_shot_hit(key, at)
			rpc_clients(&"_rpc_shot_hit", key, at)
			_damage(victim, owner, shot["damage"], Vector3.ZERO)
			if float(shot["splash"]) > 0.0:
				_splash(owner, at, shot["damage"], shot["splash"], victim)
		elif t1 >= float(shot["end"]):
			_server_shots.erase(key)
			if float(shot["splash"]) > 0.0:
				_splash(owner, b, shot["damage"], shot["splash"], -1)


## Explosion einer Rakete: Schaden nach Abstand für alle Gegner im Umkreis (außer dem direkt Getroffenen).
func _splash(owner: int, at: Vector3, damage: float, radius: float, skip: int) -> void:
	for id in _alive.duplicate():
		if id == owner or id == skip or _same_team(id, owner):
			continue
		var pos := _avatars.get_raw_position(id) + Vector3.UP * 1.5
		var distance := maxf(0.0, pos.distance_to(at) - Parts.RADIUS)
		if distance < radius:
			_damage(id, owner, damage * (1.0 - 0.6 * distance / radius), Vector3.ZERO)


## Nahkampf (Hammer: kind 0, Boxarm: kind 1).
@rpc("any_peer", "call_remote", "reliable")
func _rpc_melee(kind: int, yaw: float) -> void:
	if is_server():
		_server_melee(get_sender_id(), kind, yaw)


func _server_melee(attacker: int, kind: int, yaw: float) -> void:
	if _state != State.FIGHT or not _alive.has(attacker) or not is_finite(yaw):
		return
	var stats := Parts.stats(_loadouts.get(attacker, {}))
	var weapon: Dictionary = stats["weapon"]
	var damage := 0.0
	var reach := 0.0
	var knock := 0.0
	if kind == 0:
		if not weapon["melee"] or not NetworkManager.allow_request(attacker, "melee0", int(float(stats["cooldown"]) * 750.0 / _modules.fire_factor(attacker))):
			return
		damage = weapon["damage"]
		reach = weapon["reach"]
		knock = Parts.HAMMER_KNOCK
	else:
		if stats["action"] != "punch" or not NetworkManager.allow_request(attacker, "melee1", int(Parts.PUNCH_COOLDOWN * 750.0)):
			return
		damage = Parts.PUNCH_DAMAGE
		reach = Parts.PUNCH_REACH
		knock = Parts.PUNCH_KNOCK
	_on_swung(attacker, kind)
	rpc_clients(&"_rpc_swung", attacker, kind)
	var from := _avatars.get_raw_position(attacker)
	var positions := {}
	for id in _alive:
		if id != attacker and not _same_team(id, attacker):
			positions[id] = _avatars.get_raw_position(id)
	for id in Parts.melee_targets(from, yaw, reach, positions):
		_damage(id, attacker, damage, Parts.knock_impulse(from, positions[id], knock))


## Düsenarm: nur fürs Bild bei den anderen (Laufen ist ohnehin Sache des Spielers).
@rpc("any_peer", "call_remote", "reliable")
func _rpc_dash() -> void:
	if not is_server() or _state != State.FIGHT:
		return
	var id := get_sender_id()
	if _alive.has(id) and NetworkManager.allow_request(id, "dash", int(Parts.DASH_COOLDOWN * 700.0)):
		_on_dashed(id)
		rpc_clients(&"_rpc_dashed", id)


func _damage(victim: int, attacker: int, amount: float, impulse: Vector3) -> void:
	if not _alive.has(victim) or _state != State.FIGHT:
		return
	var armor: float = Parts.stats(_loadouts.get(victim, {}))["armor"]
	armor = 1.0 - (1.0 - armor) * (1.0 - _modules.armor_of(victim))
	var dealt := minf(float(_hp[victim]), Parts.absorb(amount, armor))
	var hp := float(_hp[victim]) - Parts.absorb(amount, armor)
	_last_hit_at[victim] = _fight_time
	_hp_dirty.erase(victim)
	_on_damage(victim, attacker, dealt, maxf(0.0, hp), impulse)
	rpc_clients(&"_rpc_damage", victim, attacker, dealt, maxf(0.0, hp), impulse)
	if hp <= 0.0:
		_eliminate(victim, attacker, "")


func _eliminate(victim: int, attacker: int, cause: Variant) -> void:
	_alive.erase(victim)
	_died_at[victim] = _fight_time
	_score[victim] = float(_score.get(victim, 0.0)) + floorf(_fight_time)
	NetworkManager.log_info("Mongo-Mechs: %s ist raus (%s)" % [get_player_name(victim),
			Loc.german(cause) if Loc.german(cause) != "" else "abgeschossen von %s" % get_player_name(attacker) if attacker >= 0 else "zerstört"])
	_on_out(victim, attacker, cause)
	rpc_clients(&"_rpc_out", victim, attacker, cause)


func _end_fight() -> void:
	# Wer noch steht, hat die ganze Kampfzeit überlebt
	for id in _alive:
		_score[id] = float(_score.get(id, 0.0)) + FIGHT_TIME
	_server_shots.clear()
	var result := { "score": _score.duplicate(), "kills": _kills.duplicate(), "damage": _damage_done.duplicate(),
			"survivors": _alive.duplicate() }
	_timer = END_TIME
	NetworkManager.log_info("Mongo-Mechs: Punkte %s" % str(_rounded(_score)))
	_on_fight_end(result)
	rpc_clients(&"_rpc_fight_end", result)


func _finish_game() -> void:
	if _state == State.DONE or not is_server():
		return
	if _state == State.FIGHT:
		for id in _alive:
			_score[id] = float(_score.get(id, 0.0)) + floorf(_fight_time)
	var ranking := make_ranking(_rounded(_score))
	var best: Array = ranking[0] if not ranking.is_empty() else []
	var text := winner_message(winner_labels(best))
	_on_game_over(text, best)
	rpc_clients(&"_rpc_game_over", text, best)
	finish(ranking)


func _rounded(scores: Dictionary) -> Dictionary:
	var result := {}
	for id: int in scores:
		if players.has(id):
			result[id] = roundi(scores[id])
	return result


# --- Ereignisse (Server ruft direkt auf, Clients per RPC) -----------------------------

@rpc("authority", "call_remote", "reliable")
func _rpc_build(data: Dictionary) -> void:
	_on_build(data)


@rpc("authority", "call_remote", "reliable")
func _rpc_loadout(id: int, loadout: Dictionary) -> void:
	_on_loadout(id, loadout)


@rpc("authority", "call_remote", "reliable")
func _rpc_ready_list(ids: Array) -> void:
	_ready_ids = ids.duplicate()
	_refresh_build_panel()


@rpc("authority", "call_remote", "reliable")
func _rpc_fight(data: Dictionary) -> void:
	_on_fight(data)


@rpc("authority", "call_remote", "reliable")
func _rpc_shots(first: int, owner: int, seq: int, weapon_id: String, origin: Vector3, yaw: float) -> void:
	_on_shots(first, owner, seq, weapon_id, origin, yaw)


@rpc("authority", "call_remote", "reliable")
func _rpc_shot_hit(key: int, at: Vector3) -> void:
	_on_shot_hit(key, at)


@rpc("authority", "call_remote", "reliable")
func _rpc_swung(id: int, kind: int) -> void:
	_on_swung(id, kind)


@rpc("authority", "call_remote", "reliable")
func _rpc_dashed(id: int) -> void:
	_on_dashed(id)


@rpc("authority", "call_remote", "reliable")
func _rpc_damage(victim: int, attacker: int, dealt: float, hp: float, impulse: Vector3) -> void:
	_on_damage(victim, attacker, dealt, hp, impulse)


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_hp(states: Dictionary) -> void:
	for id: int in states:
		if _alive.has(id):
			_hp[id] = states[id]


@rpc("authority", "call_remote", "reliable")
func _rpc_out(victim: int, attacker: int, cause: Variant) -> void:
	_alive.erase(victim)
	_on_out(victim, attacker, cause)


@rpc("authority", "call_remote", "reliable")
func _rpc_fight_end(result: Dictionary) -> void:
	_on_fight_end(result)


@rpc("authority", "call_remote", "reliable")
func _rpc_player_left(id: int) -> void:
	_alive.erase(id)
	_on_player_left(id)


@rpc("authority", "call_remote", "reliable")
func _rpc_game_over(text: Variant, winners: Array) -> void:
	_on_game_over(text, winners)


func _on_build(data: Dictionary) -> void:
	_state = State.BUILD
	_time_left = BUILD_TIME
	_options = data["options"]
	_ready_ids.clear()
	var loadouts: Dictionary = data["loadouts"]
	for id: int in loadouts:
		_on_loadout(id, loadouts[id])
	_bot_build_wait = randf_range(1.5, 5.0)
	if _camera:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_fill_build_panel()
		_build_panel.visible = is_participant()
		if _new_here:
			_demo_text = PICK_HINT


func _on_loadout(id: int, loadout: Dictionary) -> void:
	if id == local_id() and _state == State.BUILD and _loadouts.get(id, {}) == loadout:
		_refresh_build_panel() # nur die Bestätigung der eigenen Wahl: nicht neu aufbauen, sonst bricht das Vorführen ab
		return
	_loadouts[id] = loadout.duplicate()
	var stats := Parts.stats(loadout)
	_hp[id] = stats["hp"]
	_max_hp[id] = stats["hp"]
	var avatar := _avatars.get_avatar(id)
	if avatar:
		avatar.character.position.y = float(stats["seat"]) + 0.1
	if _looks.has(id):
		(_looks[id] as MechLook).build(loadout, NetworkManager.get_player_color(id))
		if _hp_tags.has(id):
			_hp_tags[id].position.y = float(stats["top"]) + 0.2
	_refresh_build_panel()
	if _camera and _state == State.BUILD and _looks.has(id):
		_spawn_sparks(_avatars.get_avatar(id).global_position + Vector3.UP * 2.0, Color(1.8, 1.6, 0.8), 10)


func _on_fight(data: Dictionary) -> void:
	_state = State.FIGHT
	_time_left = FIGHT_TIME
	var loadouts: Dictionary = data["loadouts"]
	for id: int in loadouts:
		if loadouts[id] != _loadouts.get(id, {}):
			_on_loadout(id, loadouts[id])
	_alive.clear()
	for id: int in data["alive"]:
		_alive.append(id)
	_fire_cooldown = 0.5
	_arm_cooldown = 0.5
	_end_demo()
	_help.step_bottom = 160.0 # im Kampf über den Lebenspunkten
	_modules.begin()
	var own := _avatars.local_avatar
	if own and _alive.has(own.player_id):
		var stats := Parts.stats(_loadouts.get(own.player_id, {}))
		own.speed_factor = stats["speed"]
		own.jump_factor = stats["jump"]
		own.face_camera = true
		own.controls_enabled = true
	if _camera:
		if _build_panel:
			_build_panel.visible = false
		_camera.set_process_unhandled_input(true)
		_camera.distance = 10.0
		_camera.arm_offset = Vector3.ZERO
		if own:
			_camera.yaw = own.facing
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if is_participant() else Input.MOUSE_MODE_VISIBLE
		_center_label.text = "Kampf!"
		Sfx.play("gong", -4.0)
		_after(1.2, func() -> void:
			if _state == State.FIGHT and _center_label.text == "Kampf!":
				_center_label.text = "")
	_update_hp_tags()


## Schuss mit allen Geschossen zeigen (der eigene fliegt schon seit dem Klick).
func _on_shots(first: int, owner: int, seq: int, weapon_id: String, origin: Vector3, yaw: float) -> void:
	if _state != State.FIGHT:
		return
	var weapon: Dictionary = Parts.WEAPONS.get(weapon_id, Parts.WEAPONS["mg"])
	var yaws := Parts.pellet_yaws(weapon_id, yaw, seq)
	for i in yaws.size():
		var key := first + i
		if owner == local_id() and not is_server():
			_rekey_shot(-(seq * 10 + i), key)
			continue
		_add_shot(key, owner, weapon_id, origin, Parts.forward(yaws[i]) * float(weapon["speed"]), weapon["reach"])
	if owner != local_id() and _looks.has(owner):
		(_looks[owner] as MechLook).recoil()
		if _camera:
			_play_shot_sound(weapon_id, origin)


func _on_shot_hit(key: int, at: Vector3) -> void:
	var shot: Dictionary = _shots.get(key, {})
	_remove_shot(key)
	if _camera:
		if str(shot.get("weapon", "")) == "rakete":
			Explosion.spawn(_effects, at, 0.7, 30.0)
		else:
			_spawn_sparks(at, Color(1.6, 1.2, 0.5), 8)


func _on_swung(id: int, kind: int) -> void:
	if id == local_id() or not _looks.has(id):
		return
	var look: MechLook = _looks[id]
	if kind == 0:
		look.swing()
	else:
		look.punch()
	if _camera:
		Sfx.play_at("tung_wurf", _avatars.get_avatar(id).global_position + Vector3.UP * 2.0, -4.0, 16.0, 0.1, 0.6)


func _on_dashed(id: int) -> void:
	if id != local_id() and _looks.has(id):
		(_looks[id] as MechLook).thrust()
		if _camera:
			Sfx.play_at("boost", _avatars.get_avatar(id).global_position, -6.0, 16.0)


func _on_damage(victim: int, attacker: int, dealt: float, hp: float, impulse: Vector3) -> void:
	_hp[victim] = hp
	if attacker >= 0 and attacker != victim:
		_score[attacker] = float(_score.get(attacker, 0.0)) + dealt
		_damage_done[attacker] = float(_damage_done.get(attacker, 0.0)) + dealt
	var avatar := _avatars.get_avatar(victim)
	if avatar and avatar.is_local and impulse.length() > 0.1 and _alive.has(victim):
		avatar.knockback(impulse)
	_update_hp_tags()
	if _camera and avatar:
		if impulse.length() > 0.1:
			Sfx.play_at("rempler", avatar.global_position, 0.0, 16.0, 0.1, 0.7)
			_spawn_sparks(avatar.global_position + Vector3.UP * 2.0, Color(1.6, 1.2, 0.5), 14)
		if victim == local_id():
			_hit_flash = 1.0
			_camera.kick(clampf(dealt / 40.0, 0.08, 0.5))
		elif attacker == local_id():
			Sfx.play("laser_treffer", -10.0, 0.05)


func _on_out(victim: int, attacker: int, cause: Variant) -> void:
	if attacker >= 0 and attacker != victim:
		_kills[attacker] = int(_kills.get(attacker, 0)) + 1
		_score[attacker] = float(_score.get(attacker, 0.0)) + KILL_BONUS
	_hp[victim] = 0.0
	_modules.on_out(victim)
	if not is_server(): # Überlebenszeit (der Server hat sie schon in _eliminate gezählt)
		_score[victim] = float(_score.get(victim, 0.0)) + floorf(FIGHT_TIME - _time_left)
	var avatar := _avatars.get_avatar(victim)
	if avatar:
		avatar.controls_enabled = false
		avatar.forced_anim = "fall"
		if _camera:
			Explosion.spawn(_effects, avatar.global_position + Vector3.UP * 1.8, 1.2, 40.0)
	if _looks.has(victim):
		(_looks[victim] as MechLook).set_wrecked(true)
	_update_hp_tags()
	if _feed == null:
		return
	if Loc.render(cause) != "":
		_add_feed(Loc.render(cause))
	elif attacker >= 0:
		_add_feed("%s  ✹  %s" % [get_player_name(attacker), get_player_name(victim)])
	else:
		_add_feed(tr("%s ist zerstört") % get_player_name(victim))
	if victim == local_id():
		_center_label.text = "Dein Mech ist zerstört!"
		_after(2.0, func() -> void:
			if _center_label.text.begins_with("Dein Mech"): # noloc
				_center_label.text = "")
	elif attacker == local_id():
		var shot := tr("Abgeschossen: %s!") % get_player_name(victim)
		_center_label.text = shot
		_after(1.5, func() -> void:
			if _center_label.text == shot:
				_center_label.text = "")


func _on_fight_end(result: Dictionary) -> void:
	_state = State.END
	_clear_shots()
	_modules.clear()
	_score = result["score"]
	_kills = result["kills"]
	_damage_done = result["damage"]
	for avatar: PlayerAvatar in _avatars.avatars.values():
		avatar.controls_enabled = false
	var survivors: Array = result["survivors"]
	for id: int in survivors:
		var avatar := _avatars.get_avatar(id)
		if avatar:
			avatar.forced_anim = "cheer"
	if _center_label == null:
		return
	if survivors.size() == 1:
		_center_label.text = tr("%s bleibt als Letzter stehen!") % get_player_name(survivors[0])
	elif survivors.is_empty():
		_center_label.text = "Alle Mechs sind Schrott!"
	else:
		_center_label.text = tr("Zeit um! %d Mechs stehen noch.") % survivors.size()
	_update_scores()


func _on_player_left(id: int) -> void:
	_avatars.remove(id)
	_looks.erase(id)
	_hp_tags.erase(id)


func _on_game_over(text: Variant, winners: Array) -> void:
	_state = State.DONE
	_clear_shots()
	for avatar: PlayerAvatar in _avatars.avatars.values():
		avatar.controls_enabled = false
		if winners.has(avatar.player_id) and _alive.has(avatar.player_id):
			avatar.forced_anim = "cheer"
	if _center_label:
		_center_label.text = Loc.render(text)
		if _build_panel:
			_build_panel.visible = false


# --- Geschosse (auf jedem Rechner zum Zeigen) -----------------------------------------

func _add_shot(key: int, owner: int, weapon_id: String, origin: Vector3, vel: Vector3, reach: float) -> void:
	if NetworkManager.is_dedicated_server():
		return # der Server rechnet mit _server_shots
	var shot := { "owner": owner, "weapon": weapon_id, "origin": origin, "vel": vel, "age": 0.0,
			"end": Parts.flight_time(origin, vel, reach, _obstacles), "node": null }
	if _camera:
		shot["node"] = _make_shot_node(weapon_id, vel)
		(shot["node"] as Node3D).position = origin
	_shots[key] = shot


func _rekey_shot(old_key: int, new_key: int) -> void:
	if _shots.has(old_key):
		_shots[new_key] = _shots[old_key]
		_shots.erase(old_key)


func _remove_shot(key: int) -> void:
	var shot: Dictionary = _shots.get(key, {})
	if shot.is_empty():
		return
	if shot["node"]:
		(shot["node"] as Node3D).queue_free()
	_shots.erase(key)


func _clear_shots() -> void:
	for key: int in _shots.keys():
		_remove_shot(key)
	_server_shots.clear()


func _step_shots(delta: float) -> void:
	for key: int in _shots.keys():
		var shot: Dictionary = _shots[key]
		shot["age"] = float(shot["age"]) + delta
		var age := minf(float(shot["age"]), float(shot["end"]))
		var pos: Vector3 = shot["origin"] + shot["vel"] * age
		if shot["node"]:
			(shot["node"] as Node3D).position = pos
		if float(shot["age"]) >= float(shot["end"]):
			# An der Wand oder am Ende der Reichweite
			if _camera:
				if shot["weapon"] == "rakete":
					Explosion.spawn(_effects, pos, 0.7, 30.0)
				else:
					_spawn_sparks(pos, Color(1.4, 1.1, 0.6), 5)
			_remove_shot(key)


func _make_shot_node(weapon_id: String, vel: Vector3) -> Node3D:
	var node := MeshInstance3D.new()
	match weapon_id:
		"mg":
			var mesh := BoxMesh.new()
			mesh.size = Vector3(0.08, 0.08, 0.9)
			node.mesh = mesh
			node.material_override = _shot_mat(Color(2.2, 1.8, 0.6))
		"schrot":
			var mesh := SphereMesh.new()
			mesh.radius = 0.09
			mesh.height = 0.18
			mesh.radial_segments = 6
			mesh.rings = 3
			node.mesh = mesh
			node.material_override = _shot_mat(Color(2.0, 1.4, 0.5))
		"plasma":
			var mesh := SphereMesh.new()
			mesh.radius = 0.28
			mesh.height = 0.56
			mesh.radial_segments = 8
			mesh.rings = 4
			node.mesh = mesh
			node.material_override = _shot_mat(Color(0.5, 2.2, 2.6))
		_:
			var mesh := CylinderMesh.new()
			mesh.top_radius = 0.12
			mesh.bottom_radius = 0.12
			mesh.height = 0.8
			mesh.radial_segments = 6
			mesh.rings = 1
			node.mesh = mesh
			node.material_override = _shot_mat(Color(0.9, 0.9, 0.9))
			var flame := MeshInstance3D.new()
			var cone := CylinderMesh.new()
			cone.top_radius = 0.0
			cone.bottom_radius = 0.14
			cone.height = 0.5
			cone.radial_segments = 6
			cone.rings = 1
			flame.mesh = cone
			flame.material_override = _shot_mat(Color(2.6, 1.2, 0.3))
			flame.position.y = -0.6
			flame.rotation.x = PI
			node.add_child(flame)
	_effects.add_child(node)
	if vel.length() > 0.01:
		node.look_at_from_position(Vector3.ZERO, vel, Vector3.UP)
		if weapon_id == "rakete":
			node.rotate_object_local(Vector3.RIGHT, -PI / 2.0)
	return node


static var _shot_mats: Dictionary = {}


func _shot_mat(color: Color) -> StandardMaterial3D:
	var key := color.to_html()
	if not _shot_mats.has(key):
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = color
		_shot_mats[key] = mat
	return _shot_mats[key]


func _play_shot_sound(weapon_id: String, origin: Vector3) -> void:
	match weapon_id:
		"mg":
			Sfx.play_at("mg_schuss", origin, -10.0, 18.0, 0.08)
		"rakete":
			Sfx.play_at("zischen", origin, -2.0, 20.0, 0.1)
		"schrot":
			Sfx.play_at("gewehr", origin, -4.0, 20.0, 0.1, 0.8)
		"plasma":
			Sfx.play_at("laser", origin, -4.0, 20.0, 0.1, 0.7)


# --- Lokal: Bauen, Schießen, Kamera ------------------------------------------------

func _own_alive() -> bool:
	var own := _avatars.local_avatar
	return own != null and _alive.has(own.player_id) and _state == State.FIGHT


func _unhandled_input(event: InputEvent) -> void:
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED or GameManager.local_menu_open:
		return
	for action: StringName in [&"aim", &"interact"]:
		if event.is_action_pressed(action) and _own_alive():
			_used[action] = true
	if event.is_action_pressed("aim"):
		_try_arm_action(_camera.yaw if _camera else 0.0)
	elif event.is_action_pressed("interact"):
		_modules.try_use()


## Wählt ein Teil (sofort sichtbar, der Server bestätigt).
func _choose(slot: String, part_id: String) -> void:
	if _state != State.BUILD or not is_participant() or _ready_ids.has(local_id()) \
			or not Parts.is_valid_choice(_options, slot, part_id):
		return
	var loadout: Dictionary = _loadouts.get(local_id(), {}).duplicate()
	loadout[slot] = part_id
	if not is_server():
		_on_loadout(local_id(), loadout)
	rpc_server(&"_rpc_choose", slot, part_id)
	if _new_here:
		_demo(slot, part_id)
	if _camera:
		Sfx.play("lampe_klick", -6.0, 0.05)


func _press_ready() -> void:
	if _state == State.BUILD and is_participant() and not _ready_ids.has(local_id()):
		rpc_server(&"_rpc_ready")


# --- Führung für Neulinge ----------------------------------------------------------------

## Führt das eben gewählte Teil am eigenen Mech vor. Nur hier zu sehen, nichts davon wirkt oder geht an den Server.
func _demo(slot: String, part_id: String) -> void:
	_end_demo()
	var own := _avatars.local_avatar
	var look: MechLook = _looks.get(local_id())
	if own == null or look == null:
		return
	var part_name := tr(Parts.part(slot, part_id)["name"])
	_demo_text = tr("%s: wirkt von selbst") % part_name
	match slot:
		"legs":
			_demo_legs = DEMO_TIME
			_demo_text = tr("%s: %s") % [part_name, tr(Parts.LEGS[part_id]["text"])]
		"arm":
			match str(Parts.ARMS[part_id]["action"]):
				"punch":
					look.punch()
					_demo_text = tr("%s: im Kampf mit {aim}") % part_name
				"dash":
					look.thrust()
					_demo_legs = DEMO_TIME * 0.5
					_demo_text = tr("%s: im Kampf mit {aim}") % part_name
				_:
					_spawn_sparks(own.global_position + Vector3.UP * 2.6, Color(0.6, 1.8, 1.0), 14)
		"weapon":
			_demo_text = tr("%s: im Kampf mit {primary}") % part_name
			if Parts.WEAPONS[part_id]["melee"]:
				look.swing()
				Sfx.play_at("tung_wurf", own.global_position + Vector3.UP * 2.0, -4.0, 16.0, 0.1, 0.6)
			else:
				_demo_shot(part_id)
				if part_id == "mg":
					for i in 5:
						_after(0.13 * (i + 1), _demo_shot.bind(part_id))
		"module":
			_demo_text = tr("%s: im Kampf mit {interact}") % part_name
			_modules.demo(local_id(), part_id, DEMO_TIME)


func _demo_shot(weapon_id: String) -> void:
	var own := _avatars.local_avatar
	if _state != State.BUILD or own == null or _loadouts[own.player_id]["weapon"] != weapon_id:
		return
	var weapon: Dictionary = Parts.WEAPONS[weapon_id]
	var origin := muzzle(own.global_position, own.facing, Parts.stats(_loadouts[own.player_id]))
	for yaw in Parts.pellet_yaws(weapon_id, own.facing, _demo_shots):
		_demo_shots += 1
		_add_shot(DEMO_SHOT - _demo_shots, own.player_id, weapon_id, origin, Parts.forward(yaw) * float(weapon["speed"]), weapon["reach"])
	(_looks[own.player_id] as MechLook).recoil()
	_play_shot_sound(weapon_id, origin)


func _end_demo() -> void:
	_demo_text = ""
	_demo_legs = 0.0
	for key: int in _shots.keys():
		if key < DEMO_SHOT:
			_remove_shot(key)


## Tasten des eigenen Mechs, die er in diesem Kampf noch nicht benutzt hat: [[Aktion, Name], …].
func _unused_keys() -> Array:
	var loadout: Dictionary = _loadouts.get(local_id(), {})
	if loadout.is_empty():
		return []
	var keys := [[&"primary", Parts.WEAPONS[loadout["weapon"]]["name"]]]
	if Parts.ARMS[loadout["arm"]]["action"] != "":
		keys.append([&"aim", Parts.ARMS[loadout["arm"]]["name"]])
	keys.append([&"interact", _modules.title(local_id())])
	return keys.filter(func(k: Array) -> bool: return not _used.has(k[0]))


func _update_guide() -> void:
	if not _new_here:
		return
	if _state == State.BUILD:
		var text := PICK_HINT_PAD if _demo_text == PICK_HINT and MenuPad.pad() >= 0 else _demo_text
		_help.step(Keybinds.fill(text) if not _ready_ids.has(local_id()) else "")
		return
	if not _own_alive():
		_help.step("")
		return
	var parts := PackedStringArray()
	for key: Array in _unused_keys():
		parts.append("%s: %s" % [Keybinds.label(key[0]), tr(key[1])])
	_help.step("   ·   ".join(parts))
	if parts.is_empty():
		_new_here = false
		GameHelp.mark_seen(KEYS_KEY)


## Schuss oder Hammerschlag in Richtung yaw.
func _try_fire(yaw: float) -> void:
	var own := _avatars.local_avatar
	if not _own_alive() or _fire_cooldown > 0.0:
		return
	var stats := Parts.stats(_loadouts.get(own.player_id, {}))
	var weapon: Dictionary = stats["weapon"]
	var weapon_id: String = _loadouts[own.player_id]["weapon"]
	_fire_cooldown = float(stats["cooldown"]) / _modules.fire_factor(own.player_id)
	var look: MechLook = _looks.get(own.player_id)
	if weapon["melee"]:
		if look:
			look.swing()
			Sfx.play_at("tung_wurf", own.global_position + Vector3.UP * 2.0, -4.0, 16.0, 0.1, 0.6)
		rpc_server(&"_rpc_melee", 0, yaw)
		return
	_seq += 1
	var origin := muzzle(own.global_position, yaw, stats)
	if not is_server():
		var yaws := Parts.pellet_yaws(weapon_id, yaw, _seq)
		for i in yaws.size():
			_add_shot(-(_seq * 10 + i), own.player_id, weapon_id, origin, Parts.forward(yaws[i]) * float(weapon["speed"]),
					weapon["reach"])
	if look:
		look.recoil()
		_play_shot_sound(weapon_id, origin)
	rpc_server(&"_rpc_fire", _seq, origin, yaw)


## Mündung: rechts am Mech, in Höhe der Waffe.
static func muzzle(base: Vector3, yaw: float, stats: Dictionary) -> Vector3:
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	return base + Vector3.UP * float(stats["muzzle"]) + (right * 1.0 + Parts.forward(yaw) * 0.9) * Parts.SCALE


## Gier, bei der die Flugbahn aus der Mündung (rechts am Mech) genau durch target geht.
static func aim_yaw(base: Vector3, target: Vector3, stats: Dictionary) -> float:
	var yaw := atan2(-(target.x - base.x), -(target.z - base.z))
	for i in 4:
		var from := muzzle(base, yaw, stats)
		yaw = atan2(-(target.x - from.x), -(target.z - from.z))
	return yaw


func _try_arm_action(yaw: float) -> void:
	var own := _avatars.local_avatar
	if not _own_alive() or _arm_cooldown > 0.0:
		return
	var stats := Parts.stats(_loadouts.get(own.player_id, {}))
	var look: MechLook = _looks.get(own.player_id)
	match stats["action"]:
		"punch":
			_arm_cooldown = Parts.PUNCH_COOLDOWN
			if look:
				look.punch()
			rpc_server(&"_rpc_melee", 1, yaw)
		"dash":
			_arm_cooldown = Parts.DASH_COOLDOWN
			var dir := Vector3(own.velocity.x, 0.0, own.velocity.z)
			if dir.length() < 0.5:
				dir = Parts.forward(yaw)
			own.knockback(dir.normalized() * Parts.DASH_SPEED + Vector3.UP * 2.0)
			if look:
				look.thrust()
			if _camera:
				Sfx.play("boost", -6.0, 0.05)
			rpc_server(&"_rpc_dash")


func _local_tick(delta: float) -> void:
	_fire_cooldown = maxf(0.0, _fire_cooldown - delta)
	_arm_cooldown = maxf(0.0, _arm_cooldown - delta)
	_hit_flash = maxf(0.0, _hit_flash - delta * 2.5)
	var own := _avatars.local_avatar
	if own == null:
		return
	if _state == State.BUILD and own.bot:
		_bot_build_tick(delta)
	if not _own_alive():
		return
	if _camera:
		own.camera_yaw = _camera.yaw
	own.speed_factor = float(Parts.stats(_loadouts.get(own.player_id, {}))["speed"]) * _modules.speed_factor(own.player_id)
	if own.bot:
		_bot_tick(delta)
	elif Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not GameManager.local_menu_open \
			and Input.is_action_pressed("primary"):
		_used[&"primary"] = true
		_try_fire(_camera.yaw if _camera else own.facing)
	# Weicher Abstand: Mechs schieben sich auseinander
	var mine := own.global_position
	for id in _alive:
		if id == own.player_id:
			continue
		var other := _avatars.get_avatar(id)
		if other == null:
			continue
		var offset := mine - other.global_position
		offset.y = 0.0
		var distance := offset.length()
		if distance < BODY_DISTANCE and distance > 0.01:
			var push := offset / distance * (BODY_DISTANCE - distance)
			own.global_position += push * 0.5
			own.velocity += push * 4.0


func _update_camera(delta: float) -> void:
	var own := _avatars.local_avatar
	if _state == State.BUILD or _state == State.WAITING:
		# Beim Bauen dreht sich die Kamera langsam um den eigenen Mech
		_camera.yaw += delta * 0.25
		_camera.distance = 9.0
		# Eigener Mech rechts im Bild, links steht die Auswahl
		_camera.arm_offset = Vector3(-3.2, 0, 0) if _build_panel and _build_panel.visible else Vector3.ZERO
		return
	if own and _alive.has(own.player_id):
		_camera.target = own
		return
	if _alive.is_empty() or _state != State.FIGHT:
		return
	if Input.is_action_just_pressed("spectate_next"):
		_spectate_index += 1
	if Input.is_action_just_pressed("spectate_prev"):
		_spectate_index -= 1
	var watched := _alive[posmod(_spectate_index, _alive.size())]
	var target := _avatars.get_avatar(watched)
	show_spectating(watched)
	if target and _camera.target != target:
		_camera.target = target
		_camera.snap_to_target()


func _update_looks(delta: float) -> void:
	for id: int in _looks:
		var avatar := _avatars.get_avatar(id)
		if avatar == null:
			continue
		var look: MechLook = _looks[id]
		look.rotation.y = avatar.facing
		var speed := Vector2(avatar.velocity.x, avatar.velocity.z).length() if avatar.is_local else \
				(1.0 if avatar.anim == "run" else 0.0) * PlayerAvatar.SPEED
		if id == local_id() and _demo_legs > 0.0:
			_demo_legs -= delta
			speed = PlayerAvatar.SPEED
		look.animate(delta, speed / PlayerAvatar.SPEED)


# --- Testbots ----------------------------------------------------------------------

func _bot_build_tick(delta: float) -> void:
	_bot_build_wait -= delta
	if _bot_build_wait > 0.0 or _ready_ids.has(local_id()):
		return
	_bot_build_wait = 100.0
	for slot in Parts.SLOTS:
		var ids: Array = _options.get(slot, [])
		if not ids.is_empty():
			_choose(slot, ids.pick_random())
	_after(0.5, _press_ready)


## Läuft zum nächsten Gegner, hält Abstand passend zur Waffe und läuft seitlich, um Deckungen herum.
func _bot_brain(pos: Vector3) -> Vector2:
	var flat := Vector2(pos.x, pos.z)
	var dir := Vector2.ZERO
	var target := _bot_target(pos)
	if target:
		var to := Vector2(target.global_position.x - pos.x, target.global_position.z - pos.z)
		var weapon: Dictionary = Parts.stats(_loadouts.get(local_id(), {}))["weapon"]
		var want := 1.6 if weapon["melee"] else float(weapon["reach"]) * 0.55
		if to.length() > want + 1.5:
			dir = to.normalized()
		elif to.length() < want - 2.0:
			dir = -to.normalized()
		dir += to.normalized().orthogonal() * _bot_strafe * 0.7
	elif flat.length() > 3.0:
		dir = -flat.normalized()
	for box: AABB in _obstacles:
		if box.size.x > _half or box.size.z > _half:
			continue # Außenmauern
		var center := Vector2(box.get_center().x, box.get_center().z)
		var away := flat - center
		var reach := maxf(box.size.x, box.size.z) * 0.5 + 1.6
		if away.length() < reach and away.length() > 0.01:
			dir += away.normalized() * (reach - away.length()) * 1.2
	var edge := _half - 2.5
	if absf(flat.x) > edge or absf(flat.y) > edge:
		dir -= flat.normalized() * 1.5
	return dir.normalized() if dir.length() > 0.05 else Vector2.ZERO


func _bot_target(pos: Vector3) -> PlayerAvatar:
	var own := _avatars.local_avatar
	var best: PlayerAvatar = null
	var best_distance := INF
	for id in _alive:
		if id == own.player_id or _same_team(id, own.player_id):
			continue
		var other := _avatars.get_avatar(id)
		if other == null:
			continue
		var distance := other.global_position.distance_to(pos) - (BOT_KEEP if id == _bot_target_id else 0.0)
		if distance < best_distance:
			best_distance = distance
			best = other
	_bot_target_id = best.player_id if best else -1
	return best


func _bot_tick(delta: float) -> void:
	var own := _avatars.local_avatar
	_bot_strafe_wait -= delta
	if _bot_strafe_wait <= 0.0:
		_bot_strafe_wait = randf_range(1.0, 2.5)
		_bot_strafe = -_bot_strafe if randf() < 0.7 else 0.0
		if _bot_strafe == 0.0:
			_bot_strafe = 1.0 if randf() < 0.5 else -1.0
	_bot_arm_wait -= delta
	var target := _bot_target(own.global_position)
	if target == null:
		return
	var stats := Parts.stats(_loadouts.get(own.player_id, {}))
	var weapon: Dictionary = stats["weapon"]
	var to := target.global_position - own.global_position
	to.y = 0.0
	var distance := to.length()
	var aim := atan2(-to.x, -to.z) if weapon["melee"] else aim_yaw(own.global_position, target.global_position, stats)
	# Oberkörper und Kamera drehen weich mit; die Streuung bekommt nur der einzelne Schuss. Beides zusammen
	# ließ den Mech früher in jedem Bild zucken.
	own.camera_yaw = lerp_angle(own.camera_yaw, aim, 1.0 - exp(-BOT_TURN * delta))
	if _camera:
		_camera.yaw = own.camera_yaw
	var yaw := aim + randf_range(-0.02, 0.02)
	if absf(angle_difference(own.camera_yaw, aim)) > BOT_AIMED:
		pass # dreht sich erst noch zum neuen Ziel
	elif weapon["melee"]:
		if distance < float(weapon["reach"]) + Parts.RADIUS - 0.3:
			_try_fire(yaw)
	elif distance < float(weapon["reach"]) * 0.95:
		# Nur schießen, wenn keine Deckung dazwischen steht
		var origin := muzzle(own.global_position, yaw, stats)
		var vel := Parts.forward(yaw) * float(weapon["speed"])
		if Parts.flight_time(origin, vel, distance, _obstacles) >= (distance - Parts.RADIUS) / float(weapon["speed"]) - 0.01:
			_try_fire(yaw)
	_modules.bot_tick(delta, distance)
	if _bot_arm_wait <= 0.0:
		match stats["action"]:
			"punch":
				if distance < Parts.PUNCH_REACH + Parts.RADIUS - 0.3:
					_bot_arm_wait = randf_range(1.5, 3.0)
					_try_arm_action(yaw)
			"dash":
				_bot_arm_wait = randf_range(4.0, 8.0)
				_try_arm_action(yaw)


# --- Effekte -----------------------------------------------------------------------

func _spawn_sparks(pos: Vector3, color: Color, amount: int) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = false # erst am Zielort starten, sonst pufft es am Ursprung (Kartenmitte)
	p.explosiveness = 0.95
	p.amount = amount
	p.lifetime = 0.45
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = 3.0
	p.initial_velocity_max = 7.0
	p.gravity = Vector3(0, -14, 0)
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.07, 0.07, 0.07)
	mesh.material = _shot_mat(color)
	p.mesh = mesh
	_effects.add_child(p)
	p.global_position = pos
	p.emitting = true
	_after(p.lifetime + 0.4, p.queue_free)


## callback nach seconds Sekunden aufrufen – nur solange das Minispiel existiert.
func _after(seconds: float, callback: Callable) -> void:
	var tween := create_tween()
	tween.tween_interval(seconds)
	tween.tween_callback(callback)


# --- HUD ---------------------------------------------------------------------------

func _add_hp_tag(id: int) -> void:
	var avatar := _avatars.get_avatar(id)
	if avatar == null:
		return
	var tag := Label3D.new()
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.no_depth_test = true
	tag.fixed_size = true
	tag.pixel_size = 0.0007
	tag.font_size = 40
	tag.outline_size = 10
	tag.outline_modulate = Color.BLACK
	tag.render_priority = 10
	tag.outline_render_priority = 9
	tag.position = Vector3(0, 4.0, 0)
	tag.offset = Vector2(0, 52)
	avatar.add_child(tag)
	_hp_tags[id] = tag


func _update_hp_tags() -> void:
	for id: int in _hp_tags:
		var tag: Label3D = _hp_tags[id]
		var share := clampf(float(_hp.get(id, 0.0)) / maxf(1.0, float(_max_hp.get(id, 1.0))), 0.0, 1.0)
		tag.text = hp_bar(share, 10)
		tag.modulate = hp_color(share)
		tag.visible = _state == State.FIGHT and _alive.has(id) and id != local_id()


static func hp_bar(share: float, cells: int) -> String:
	var filled := clampi(ceili(share * cells), 0, cells)
	return "▮".repeat(filled) + "▯".repeat(cells - filled)


## Grün bei voller Gesundheit, über Gelb zu Rot.
static func hp_color(share: float) -> Color:
	var red := Color(1.0, 0.25, 0.2)
	var yellow := Color(1.0, 0.85, 0.2)
	var green := Color(0.35, 1.0, 0.4)
	return red.lerp(yellow, clampf(share * 2.0, 0.0, 1.0)) if share < 0.5 else yellow.lerp(green, (share - 0.5) * 2.0)


func _build_hud() -> void:
	_status_label = _make_label(24, Color.WHITE)
	_status_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_status_label.position = Vector2(-300, 12)
	_status_label.custom_minimum_size = Vector2(600, 0)
	_hud.add_child(_status_label)

	_center_label = _make_label(40, Color(1, 0.85, 0.35))
	_center_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_center_label.position = Vector2(-450, -170)
	_center_label.custom_minimum_size = Vector2(900, 0)
	_center_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hud.add_child(_center_label)

	_crosshair = _make_label(30, Color.WHITE)
	_crosshair.text = "+"
	_crosshair.custom_minimum_size = Vector2(40, 40)
	_crosshair.size = Vector2(40, 40)
	_crosshair.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hud.add_child(_crosshair)

	_hp_label = _make_label(30, Color.WHITE)
	_hp_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_hp_label.position = Vector2(24, -110)
	_hp_label.custom_minimum_size = Vector2(440, 0)
	_hp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_hud.add_child(_hp_label)

	_cooldown_label = _make_label(22, Color.WHITE)
	_cooldown_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_cooldown_label.position = Vector2(-380, -118)
	_cooldown_label.custom_minimum_size = Vector2(360, 0)
	_cooldown_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hud.add_child(_cooldown_label)

	_hint_label = _make_label(20, Color(0.9, 0.9, 0.9))
	_hint_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_hint_label.position = Vector2(-450, -40)
	_hint_label.custom_minimum_size = Vector2(900, 0)
	_hud.add_child(_hint_label)

	_score_label = _make_label(18, Color(1, 0.92, 0.7))
	_score_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_score_label.position = Vector2(-316, 12)
	_score_label.custom_minimum_size = Vector2(300, 0)
	_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hud.add_child(_score_label)

	_feed = VBoxContainer.new()
	_feed.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_feed.position = Vector2(16, 48)
	_feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_feed)

	_build_build_panel()
	_update_scores()


## Auswahl beim Bauen: je Platz (vier) eine Zeile mit drei Karten, darunter „Fertig!“ und die Werte.
func _build_build_panel() -> void:
	_build_panel = PanelContainer.new()
	_build_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_build_panel.position = Vector2(20, 48)
	var style := PartyTheme.box(Color(PartyTheme.NIGHT, 0.9), Color(PartyTheme.VIOLET, 0.5), 2, 14, 12, 8)
	_build_panel.add_theme_stylebox_override("panel", style)
	_build_panel.visible = false
	_hud.add_child(_build_panel)
	MenuPad.window(_build_panel, func() -> void: pass) # am Controller Steuerkreuz und A, B tut nichts


func _fill_build_panel() -> void:
	for child in _build_panel.get_children():
		child.queue_free()
	_option_buttons.clear()
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	_build_panel.add_child(box)
	var title := PartyTheme.title("Mech bauen", 26)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	box.add_child(title)
	for slot in Parts.SLOTS:
		var head := PartyTheme.title(Parts.SLOT_NAMES[slot], 17, Color(0.85, 0.8, 1.0))
		head.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		box.add_child(head)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		box.add_child(row)
		for part_id: String in _options.get(slot, []):
			var button := Button.new()
			var p := Parts.part(slot, part_id)
			button.text = "%s\n%s" % [tr(p["name"]), Parts.card_text(slot, part_id).replace("  ·  ", "\n")]
			button.tooltip_text = p["text"]
			button.custom_minimum_size = Vector2(196, 84 if slot != "module" else 66)
			button.add_theme_font_size_override("font_size", 13)
			button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			MenuPad.reach(button)
			button.toggle_mode = true
			button.pressed.connect(_choose.bind(slot, part_id))
			row.add_child(button)
			_option_buttons["%s:%s" % [slot, part_id]] = button
	_stats_label = _make_label(16, Color(0.95, 0.95, 0.95))
	_stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	box.add_child(_stats_label)
	_ready_button = Button.new()
	_ready_button.text = "Fertig!"
	_ready_button.custom_minimum_size = Vector2(0, 40)
	_ready_button.add_theme_font_size_override("font_size", 20)
	MenuPad.reach(_ready_button)
	_ready_button.pressed.connect(_press_ready)
	box.add_child(_ready_button)
	_refresh_build_panel()


func _refresh_build_panel() -> void:
	if _build_panel == null or _stats_label == null or not is_instance_valid(_stats_label):
		return
	var loadout: Dictionary = _loadouts.get(local_id(), {})
	for key: String in _option_buttons:
		var parts := key.split(":")
		(_option_buttons[key] as Button).set_pressed_no_signal(loadout.get(parts[0], "") == parts[1])
	var stats := Parts.stats(loadout)
	var weapon: Dictionary = stats["weapon"]
	_stats_label.text = tr("%d LP  ·  Tempo %d %%  ·  %d Schaden/s  ·  %d m") % [roundi(stats["hp"]),
			roundi(float(stats["speed"]) * 100.0), roundi(Parts.dps(loadout)), roundi(weapon["reach"])]
	var done := _ready_ids.has(local_id())
	_ready_button.disabled = done
	_ready_button.text = tr("Fertig! (%d / %d)") % [_ready_ids.size(), players.size()] if done else "Fertig!"


func _update_hud() -> void:
	match _state:
		State.BUILD:
			_status_label.text = tr("Bauen  ·  %d s") % ceili(_time_left)
		State.FIGHT:
			_status_label.text = tr("%d s   ·   %d Mechs stehen") % [ceili(_time_left), _alive.size()]
		_:
			_status_label.text = ""
	_update_scores()
	_crosshair.visible = false
	if _state == State.BUILD:
		_hp_label.text = ""
		_cooldown_label.text = ""
		_hint_label.text = ("Klick ein Teil je Zeile an, dann „Fertig!“" if MenuPad.pad() < 0 else "Controller: Steuerkreuz wählt, A bestätigt") if is_participant() else "Die anderen bauen ihre Mechs …"
		return
	if not _own_alive():
		_hp_label.text = ""
		_cooldown_label.text = ""
		if _avatars.local_avatar and _state == State.FIGHT:
			_hint_label.text = Keybinds.fill(tr("Dein Mech ist Schrott – du schaust zu ({spectate_prev} / {spectate_next}: wechseln)"))
		elif _avatars.local_avatar == null:
			_hint_label.text = "Du schaust zu."
		else:
			_hint_label.text = ""
		return
	var own := _avatars.local_avatar
	var id := own.player_id
	var share := clampf(float(_hp.get(id, 0.0)) / maxf(1.0, float(_max_hp.get(id, 1.0))), 0.0, 1.0)
	_hp_label.text = "%s  %d" % [hp_bar(share, 12), ceili(float(_hp.get(id, 0.0)))]
	_hp_label.add_theme_color_override("font_color", hp_color(share).lerp(Color(1, 0.2, 0.2), _hit_flash))
	var stats := Parts.stats(_loadouts.get(id, {}))
	var weapon: Dictionary = stats["weapon"]
	var lines: Array[String] = [tr(weapon["name"]) + "  " + (tr("bereit") if _fire_cooldown <= 0.0 else "…")]
	match stats["action"]:
		"punch":
			lines.append(tr("Boxarm") + "  " + (tr("bereit") if _arm_cooldown <= 0.0 else "%.1f s" % _arm_cooldown))
		"dash":
			lines.append(tr("Düse") + "  " + (tr("bereit") if _arm_cooldown <= 0.0 else "%.1f s" % _arm_cooldown))
	lines.append("%s %s  %s" % [Keybinds.label(&"interact"), _modules.title(id), _modules.status_text()])
	_cooldown_label.text = "\n".join(lines)
	# Fadenkreuz: dort, wohin die Waffe gerade zeigt (Mündung + ein Stück voraus)
	if _camera and _camera.camera and not weapon["melee"]:
		var aim_point := muzzle(own.global_position, _camera.yaw, stats) + Parts.forward(_camera.yaw) * minf(18.0, float(weapon["reach"]))
		if not _camera.camera.is_position_behind(aim_point):
			_crosshair.visible = true
			_crosshair.position = _camera.camera.unproject_position(aim_point) - Vector2(20, 20)
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		_hint_label.text = "Klicken, um zu spielen"
	elif _new_here: # die Führung zeigt die Tasten, bis jede einmal benutzt ist
		_hint_label.text = ""
	elif _time_left > FIGHT_TIME - 4.0:
		var action_hint := ""
		match stats["action"]:
			"punch":
				action_hint = "  ·  " + tr("{aim} zuschlagen")
			"dash":
				action_hint = "  ·  " + tr("{aim} Sprint")
		_hint_label.text = Keybinds.fill((tr("{primary} zuschlagen") if weapon["melee"] else tr("{primary} schießen (halten)")) + action_hint + "  ·  {interact} %s" % _modules.title(id))
	else:
		_hint_label.text = ""


func _update_scores() -> void:
	if _score_label == null:
		return
	var ids: Array = players.filter(func(id: int) -> bool: return NetworkManager.players.has(id) or _score.has(id))
	ids.sort_custom(func(a: int, b: int) -> bool: return float(_score.get(a, 0.0)) > float(_score.get(b, 0.0)))
	var lines: Array[String] = [tr("Punkte")]
	for id: int in ids.slice(0, 12):
		var name := get_player_name(id)
		if name.length() > 14:
			name = name.left(13) + "…"
		var mark := "" if _alive.has(id) or _state == State.BUILD else "  ✝"
		lines.append("%s  %d%s" % [name, roundi(float(_score.get(id, 0.0))), mark])
	_score_label.text = "\n".join(lines)


func _add_feed(text: String) -> void:
	var label := _make_label(20, Color.WHITE)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.text = text
	_feed.add_child(label)
	var tween := label.create_tween()
	tween.tween_interval(4.0)
	tween.tween_property(label, "modulate:a", 0.0, 1.0)
	tween.tween_callback(label.queue_free)
	while _feed.get_child_count() > 6:
		var oldest := _feed.get_child(0)
		_feed.remove_child(oldest)
		oldest.queue_free()


func _make_label(font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_constant_override("outline_size", 6)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label
