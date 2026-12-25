extends Minigame
## Mongo-Küche: Zwei Küchen (Teams) kochen gleichzeitig dieselben Bestellungen. Zutaten aus den
## Kisten holen, schneiden oder braten, auf einen Teller legen und an der Ausgabe abgeben, bevor
## der Gast die Geduld verliert. Dabei bewegt sich die Küche: Sie fährt auf einem Laster mit
## (Kurven und Bremsungen schubsen alle), treibt auf zwei Eisschollen (der Spalt reißt immer
## wieder auf) oder Sahur rennt durch (wen er erwischt, lässt alles fallen). Welche Küche dran ist,
## entscheidet die Saat der Runde.
##
## Mit 4 und mehr Spielern immer zwei Teams (ungleich große gleicht der Punkteausgleich aus);
## mit 2 oder 3 Spielern hat jeder seine eigene Küche.
##
## Netz: Der Server führt alle Stationen, Hände, Bestellungen und Punkte und schickt sie bei
## jeder Änderung (höchstens 10× pro Sekunde, sonst 2× pro Sekunde) an alle. Clients schicken nur
## „Station benutzen“ und „schneiden“; der Server prüft Abstand (gemeldete Position) und Regeln.
## Fortschritt auf Brett und Herd rechnen die Clients zwischen den Paketen selbst weiter (_predict), denn der
## Zustand sagt auch, wer wo gerade schneidet; das nächste Paket gleicht an.
## Bewegung der Küche, Bestellplan, Laster-Ereignisse und Sahurs Weg folgen aus Saat und Uhr und
## werden überall gleich gerechnet.
##
## Hilfen (minigames/shared/game_help.gd): Startmeldung mit Team, beim ersten Mal die Kette
## „Zutat → schneiden/braten → Teller → Ausgabe“, darunter der nächste Schritt passend zur Hand,
## Warnung, bevor Fleisch verbrennt, und ein Schild über der Ausgabe, sobald ein Gericht fertig ist.
## Dazu (nur Darstellung, aus dem ohnehin übertragenen Stand): Schild über jeder Figur mit dem, was
## sie trägt, Tasten-Hinweis über der Station vor einem („E: aufs Brett legen“), blaue Rahmen um
## Stationen, die zu dem passen, was man trägt, Pfanne grün (gar) bzw. rot (brennt gleich an) und
## Bestellungen mit Rand in Ampelfarbe.

##
## Probe (minigames/shared/practice.gd), nur wenn jemand die Küche noch nicht kennt: ein Probegericht. Jeder kocht für sich ein
## Käsebrötchen (Käse schneiden, aufs Brötchen, ab zur Ausgabe), ein Pfeil zeigt immer auf die nächste Station. Die Küche
## steht still. Was dabei auf den Stationen liegt, führt nur der eigene Rechner, so kommt sich niemand in die Quere, und
## der Server erfährt nichts davon.

const R := preload("res://minigames/mongo_kueche/kueche_rules.gd")
const Look := preload("res://minigames/mongo_kueche/kueche_look.gd")
const Scenery := preload("res://minigames/mongo_kueche/kuechen_kulisse.gd")
const Bon := preload("res://minigames/mongo_kueche/kuechen_bon.gd")
const HudKit := preload("res://minigames/shared/hud_kit.gd")
const Fx := preload("res://minigames/shared/fx.gd")
const Finale := preload("res://minigames/shared/finale.gd")
const CookFx := preload("res://minigames/mongo_kueche/kueche_fx.gd")
const TungLook := preload("res://minigames/tung_sahur/tung_look.gd")
const CharacterScene := preload("res://core/character/character.tscn")
const BotLevel := preload("res://core/bot_level.gd")
const Teams := preload("res://core/teams.gd")
const GameHelp := preload("res://minigames/shared/game_help.gd")
const Practice := preload("res://minigames/shared/practice.gd")
const PadPlay := preload("res://minigames/shared/pad_play.gd")
## So lange steht der nächste Schritt für alle unten; wer gerade etwas Halbfertiges trägt, sieht ihn länger.
const HELP_STEP_TIME := 40.0

## Probe: höchstens so lange, früher, wenn alle serviert haben. Gericht (Käsebrötchen), und der Teller, der schon bereitsteht.
const PRACTICE_TIME := 22.0
const PRACTICE_RECIPE := 1
const PRACTICE_PLATE := "teller:brot:r"
const GOAL := "Kocht die Bestellungen links und bringt sie zur Ausgabe!" # loc

const SYNC_MIN := 0.1
const SYNC_MAX := 0.5
const FALL_Y := -2.0
const BONK_COOLDOWN := 1.5
## Schlussbild vor der Ergebnistafel (s)
const FINALE_TIME := 4.0
## Weicht der weitergerechnete Balken so viel vom Server ab, springt er: Brett (Anteil), Herd (Sekunden)
const SNAP_BOARD := 0.25
const SNAP_STOVE := 1.0
## Höchstes Tempo der Schollen, wenn sie ihre Uhr nachholen (1 = normal)
const FLOE_CATCH_UP := 2.0

## R.Kitchen: Laster, Eisschollen oder Sahur
var variant: int = R.Kitchen.TRUCK
## Je Küche die Spieler-IDs
var members: Array = []
## Spieler-ID -> Küche
var kitchen_of: Dictionary = {}
var sizes: Array[int] = []
var biggest := 1
var stations: Array[Dictionary] = []
## Je Küche: Gegenstand je Station (Array[String]) und Fortschritt (Array[float])
var items: Array = []
var progress: Array = []
## Nur Client: was die Balken zeigen. Läuft wie progress weiter und gleitet nach einem Paket zum Stand des Servers.
var shown_progress: Array = []
## Wer gerade schneidet: Spieler-ID -> Station (vom Server, überall gleich)
var working: Dictionary = {}
var held: Dictionary = {}
## Je Küche offene Bestellungen [Rezept, Ablaufzeit, Geduld]
var orders: Array = []
var raw_scores: Array[int] = []
var served: Array[int] = []
var clock := 0.0

var _running := false
var _game_over := false
var _plan: Array = []
var _plan_index := 0
## Je Küche: so viele Ersatzbestellungen gab es schon (Bestellungen gehen nie aus)
var _refills: Array[int] = []
var _truck_events: Array = []
var _truck_index := 0
var _last_push := -10.0
var _floe_clock := 0.0 # Nur Client: Uhr der Schollen, siehe _move_floe_clock
var _seed := 0
# Nur Server
var _workers: Dictionary = {} # id -> [Station, gültig bis]
var _bonked_at: Dictionary = {}
var _dirty := true
var _sync_timer := 0.0

# Optik
var _kitchens: Array = [] # je Küche { "root", "bodies": {Seite: Körper}, "stations": [Node3D], "bars": [Node3D] }
var _shown: Array = [] # je Küche, je Station der gezeigte Gegenstand
var _held_nodes: Dictionary = {}
var _held_shown: Dictionary = {}
var _held_tags: Dictionary = {} # id -> Label3D über dem Kopf: was die Figur trägt
var _prompt: Label3D # Tasten-Hinweis über der Station vor einem
var _suggest_mat: StandardMaterial3D
var _suggest_key := "" # Hand und Stand, für die die Rahmen zuletzt gesetzt wurden
var _sahurs: Array[Character] = []
var _road_scrolls: Array[Node3D] = []
var _trucks: Array[Node3D] = []
var _camera: Camera3D
var _cam_kitchen := 0
var _spectate_index := 0
var _highlight: MeshInstance3D
var _target := -1
var _work_timer := 0.0
var _own_work := [-1, 0.0] # Station und Uhrzeit, bis zu der die eigene Figur schneidet (ohne auf den Server zu warten)
var _respawn_wait := 0.0

# HUD
var _scenery: Scenery
var _fx: Fx
var _cook_fx: Node3D # Kochen hören und sehen (kueche_fx.gd), null ohne Zuschauer
var _finale: Node # Schlussbild (finale.gd), ruft finish()
var _podium: Dictionary = {} # Spieler-ID -> Figur im Gruppenbild der Sieger
var _clock_widget: HudKit.Clock
var _board: HudKit.Board
var _center_label: Label
var _hand_label: Label
var _hint_label: Label
var _orders_box: VBoxContainer
var _feed: VBoxContainer
var _message_time := 0.0
var _orders_shown := ""
var _help: CanvasLayer
var _serve_marked := false
var _kitchen_hint_after_card := false # Küchen-Ansage kommt nach der Karte (sonst liegt sie darunter)

# Probe
var _practice: Practice
var _home_slot := 0 # eigener Startplatz in der Küche
var _practice_mark: Node3D # Station, auf die der Pfeil zeigt
var _practice_pause := 0.0 # eben serviert: erst der Haken, dann (wer mag) noch ein Gericht

# Bot
var _bot_timer := 0.0
var _bot_goal := -1
var _bot_action := ""
var _bot_use_wait := 0.0
var _bot_asm := -1
var _bot_last_pos := Vector3.ZERO
var _bot_stuck := 0.0
var _bot_side_step := 0.0
var _bot_side_dir := Vector2.ZERO

@onready var _world: Node3D = $World
@onready var _avatars: AvatarSync = $Avatars
@onready var _hud: Control = %Hud


# --- Lebenszyklus ---------------------------------------------------------------------------

func setup(p_players: Array[int], p_teams: Array) -> void:
	_seed = GameManager.round_seed
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed
	variant = rng.randi_range(0, 2)
	if is_team_mode():
		for team: Array in p_teams:
			members.append(team.duplicate())
	else:
		for id in p_players:
			members.append([id])
	for k in members.size():
		sizes.append(members[k].size())
		for id: int in members[k]:
			kitchen_of[id] = k
	biggest = sizes.max()
	stations = R.layout()
	for k in members.size():
		var row: Array[String] = []
		var prog: Array[float] = []
		row.resize(stations.size())
		row.fill("")
		prog.resize(stations.size())
		prog.fill(0.0)
		items.append(row)
		progress.append(prog)
		shown_progress.append(prog.duplicate())
		orders.append([])
		raw_scores.append(0)
		served.append(0)
		_refills.append(0)
	for id in p_players:
		held[id] = ""
	_plan = R.order_plan(_seed + 17, biggest)
	_truck_events = R.truck_events(_seed + 31)
	PadPlay.make(self).changed.connect(_fill_controls)
	_build_world()
	# Figuren: jeder in seiner Küche
	var positions: Array[Vector3] = []
	var facings: Array[float] = []
	var spots := R.spawn_spots()
	for id in p_players:
		var k: int = kitchen_of[id]
		var slot: int = members[k].find(id)
		positions.append(R.kitchen_origin(k, members.size()) + spots[slot % spots.size()])
		facings.append(0.0)
	_avatars.spawn(p_players, positions, facings)
	for id in p_players:
		var avatar := _avatars.get_avatar(id)
		if avatar:
			var k: int = kitchen_of[id]
			if is_team_mode():
				avatar.character.set_team_color(Teams.team_color(k))
			var hold := Node3D.new()
			hold.position = Vector3(0, 1.05, -0.55)
			hold.scale = Vector3.ONE * 1.35 # gut erkennbar aus der hohen Kamera
			avatar.character.add_child(hold)
			_held_nodes[id] = hold
			_held_shown[id] = ""
			if not NetworkManager.is_dedicated_server():
				var held_tag := Look.tag(avatar.character, Vector3(0, 2.2, 0), 44, 0.0008)
				held_tag.offset = Vector2(0, 62) # über dem Namen
				held_tag.visible = false
				_held_tags[id] = held_tag
	var own := _avatars.local_avatar
	if own:
		_cam_kitchen = kitchen_of.get(own.player_id, 0)
		_home_slot = members[_cam_kitchen].find(own.player_id)
		if own.bot:
			own.bot_brain = _bot_brain
			_bot_asm = _pick_assembly(own.player_id)
	if not NetworkManager.is_dedicated_server():
		_camera = Camera3D.new()
		_camera.fov = 55.0
		add_child(_camera)
		_camera.current = true
		_update_camera(1.0)
		_build_hud()
	_cook_fx = CookFx.make(self)
	_finale = Finale.make(self)
	_finale.figure_of = func(id: int) -> Node3D: return _podium.get(id)
	_help = GameHelp.make(self, "mongo_kueche")
	_help.intro_center = 0.56 # unter der Küchen-Ansage (oben in der Mitte)
	_practice = Practice.make(self, "mongo_kueche")
	_practice.sign_bottom = 400.0 # neben der Küche, unten rechts läge es auf der Ausgabe
	_practice.began.connect(_on_practice_began)
	_practice.ended.connect(_on_practice_ended)


func start() -> void:
	if is_server() and _practice.wanted():
		_practice.begin(PRACTICE_TIME, true)
	elif is_server() or not _practice.is_new_here:
		_begin_round() # auf einem Client nimmt es _on_practice_began zurück, falls doch geprobt wird


## Los geht's (nach der Probe, wenn es eine gab).
func _begin_round() -> void:
	if _running or _game_over:
		return
	_running = true
	clock = 0.0
	_floe_clock = 0.0
	# Erst jetzt: in setup() lief die Ansage hinter dem Ladescreen ab
	_show_message("%s\n%s" % [tr(R.KITCHEN_NAMES[variant]), tr(R.KITCHEN_HINTS[variant])], 6.0)
	_start_help()
	if _avatars.local_avatar:
		_avatars.local_avatar.controls_enabled = true
	if is_server():
		NetworkManager.log_info("Mongo-Küche: Die Uhr läuft (%s)" % R.KITCHEN_NAMES[variant])
		_spawn_orders()
		_send_state()


func on_player_left(id: int) -> void:
	_remove_player(id)
	rpc_clients(&"_rpc_player_left", id)
	_dirty = true


func force_finish() -> void:
	_practice.stop(false)
	_end_game()
	_finale.finish_now() # Zeit ist um: kein Schlussbild mehr, bzw. das laufende beenden


func record_variant() -> String:
	return lineup()


func _physics_process(delta: float) -> void:
	if not _running or _game_over:
		return
	clock += delta
	if is_server():
		_server_tick(delta)
	else:
		_predict(delta)
		_move_floe_clock(delta)
	_move_kitchens()


func _process(delta: float) -> void:
	_update_items()
	_update_sahurs(delta)
	if _practice.running:
		_practice_tick(delta)
	if _game_over or not _running:
		if _camera:
			_update_camera(delta)
			_update_hud(delta)
		return
	_apply_truck_events()
	_check_fall(delta)
	var own := _avatars.local_avatar
	if own and own.bot:
		_bot_tick(delta)
	elif own and _camera:
		_local_input(delta)
	if _camera:
		_update_camera(delta)
		_update_hud(delta)


# --- Server ---------------------------------------------------------------------------------

func _server_tick(delta: float) -> void:
	# Schneiden
	for id: int in _workers.keys():
		var work: Array = _workers[id]
		if float(work[1]) < clock or not kitchen_of.has(id):
			_workers.erase(id)
			continue
		var k: int = kitchen_of[id]
		var s: int = work[0]
		if R.chopped(items[k][s]) == "" or not _in_reach(id, k, s):
			_workers.erase(id)
			continue
		progress[k][s] += delta / R.CHOP_TIME
		if progress[k][s] >= 1.0:
			items[k][s] = R.chopped(items[k][s])
			progress[k][s] = 0.0
			_dirty = true
	# Wer anfängt oder aufhört, geht gleich raus: Danach rechnen die Clients ihre Balken weiter
	var now_working := {}
	for id: int in _workers:
		now_working[id] = _workers[id][0]
	if now_working != working:
		working = now_working
		_dirty = true
	# Herde
	for k in members.size():
		for s in stations.size():
			if stations[s]["type"] != R.Station.STOVE:
				continue
			var item: String = items[k][s]
			if R.COOK.has(R.ingredient_of(item)) and R.state_of(item) != "v":
				progress[k][s] += delta
				var next := R.cooked(item, progress[k][s])
				if next != item:
					items[k][s] = next
					_dirty = true
	# Bestellungen
	_spawn_orders()
	for k in members.size():
		for order: Array in orders[k].duplicate():
			if float(order[1]) <= clock:
				orders[k].erase(order)
				raw_scores[k] -= R.EXPIRED_PENALTY
				_dirty = true
				_on_event("expired", k, order[0], -R.EXPIRED_PENALTY, -1)
				rpc_clients(&"_rpc_event", "expired", k, order[0], -R.EXPIRED_PENALTY, -1)
	_refill_orders()
	# Ins Wasser gefallen: was man trägt, ist weg
	for id: int in kitchen_of:
		if held.get(id, "") != "" and _avatars.get_raw_position(id).y < FALL_Y + 0.5:
			held[id] = ""
			_dirty = true
	if variant == R.Kitchen.SAHUR:
		_sahur_hits()
	_sync_timer -= delta
	if (_dirty and _sync_timer <= SYNC_MAX - SYNC_MIN) or _sync_timer <= 0.0:
		_send_state()
	if clock >= R.ROUND_TIME:
		_end_game()


func _spawn_orders() -> void:
	while _plan_index < _plan.size() and float(_plan[_plan_index][0]) <= clock:
		var recipe: int = _plan[_plan_index][1]
		_plan_index += 1
		for k in members.size():
			if orders[k].size() < R.max_open(biggest):
				orders[k].append([recipe, clock + R.patience(recipe), R.patience(recipe)])
		_dirty = true
	_refill_orders()


## Bestellungen gehen nie aus: Ist eine Küche leer, kommt sofort die nächste (bis zum Rundenende).
func _refill_orders() -> void:
	for k in members.size():
		if orders[k].is_empty() and clock < R.ROUND_TIME:
			var recipe := R.refill_recipe(_seed + 53, _refills[k])
			_refills[k] += 1
			orders[k].append([recipe, clock + R.patience(recipe), R.patience(recipe)])
			_dirty = true


func _sahur_hits() -> void:
	var state := R.sahur_state(clock)
	if not state[1]:
		return
	for id: int in kitchen_of:
		var k: int = kitchen_of[id]
		var sahur: Vector3 = R.kitchen_origin(k, members.size()) + state[0]
		var pos := _avatars.get_raw_position(id)
		var flat := Vector2(pos.x - sahur.x, pos.z - sahur.z)
		if flat.length() > R.SAHUR_HIT or absf(pos.y) > 1.5:
			continue
		if clock - float(_bonked_at.get(id, -10.0)) < BONK_COOLDOWN:
			continue
		_bonked_at[id] = clock
		held[id] = ""
		_dirty = true
		var dir := Vector3(flat.x, 0, flat.y).normalized() if flat.length() > 0.05 else Vector3(0, 0, 1)
		_on_bonk(id, dir)
		rpc_clients(&"_rpc_bonk", id, dir)


func _in_reach(id: int, k: int, s: int) -> bool:
	var pos := _avatars.get_raw_position(id)
	var st := station_world(k, s)
	return Vector2(pos.x - st.x, pos.z - st.z).length() <= R.REACH + 0.4


## Weltposition einer Station (Mitte am Boden), mit Schollen-Versatz.
func station_world(k: int, s: int) -> Vector3:
	var pos: Vector3 = R.kitchen_origin(k, members.size()) + stations[s]["pos"]
	if variant == R.Kitchen.FLOES:
		pos.x += R.floe_offset(stations[s]["side"], floe_time())
	return pos


@rpc("any_peer", "call_remote", "reliable")
func _rpc_use(s: int) -> void:
	if not is_server() or not _running or _game_over:
		return
	var id := get_sender_id()
	if not kitchen_of.has(id) or s < 0 or s >= stations.size():
		return
	var k: int = kitchen_of[id]
	if not _in_reach(id, k, s):
		return
	var type: int = stations[s]["type"]
	var hand: String = held.get(id, "")
	if type == R.Station.SERVE:
		_serve(id, k, hand)
		return
	var result := R.use(type, items[k][s], hand, stations[s]["extra"])
	if result[0] == items[k][s] and result[1] == hand:
		return
	if result[0] != items[k][s]:
		progress[k][s] = 0.0
	items[k][s] = result[0]
	held[id] = result[1]
	_dirty = true


func _serve(id: int, k: int, hand: String) -> void:
	var recipe := R.recipe_of(hand)
	if recipe < 0:
		if R.is_plate(hand) and not R.plate_parts(hand).is_empty():
			rpc_event_to(id, "wrong", k, -1, 0)
		return
	var best: Array = []
	for order: Array in orders[k]:
		if order[0] == recipe and (best.is_empty() or float(order[1]) < float(best[1])):
			best = order
	if best.is_empty():
		rpc_event_to(id, "wrong", k, recipe, 0)
		return
	orders[k].erase(best)
	var points := R.dish_points(recipe, (float(best[1]) - clock) / float(best[2]))
	raw_scores[k] += points
	served[k] += 1
	held[id] = ""
	_dirty = true
	_on_event("served", k, recipe, points, id)
	rpc_clients(&"_rpc_event", "served", k, recipe, points, id)
	_refill_orders()


## Ereignis nur für einen Spieler (bzw. im Host-Modus direkt).
func rpc_event_to(id: int, kind: String, k: int, recipe: int, points: int) -> void:
	if id == local_id():
		_on_event(kind, k, recipe, points, id)
	elif NetworkManager.is_peer_connected(id):
		_rpc_event.rpc_id(id, kind, k, recipe, points, id)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _rpc_work(s: int) -> void:
	if not is_server() or not _running or _game_over:
		return
	var id := get_sender_id()
	if not kitchen_of.has(id) or s < 0 or s >= stations.size() or stations[s]["type"] != R.Station.BOARD:
		return
	_workers[id] = [s, clock + 0.35]


func _send_state() -> void:
	_dirty = false
	_sync_timer = SYNC_MAX
	rpc_clients.callv([&"_rpc_state"] + _state())


## Alles, was die Clients wissen müssen, in der Reihenfolge von _rpc_state.
func _state() -> Array:
	var flat_items := PackedStringArray()
	var flat_progress := PackedFloat32Array()
	for k in members.size():
		flat_items.append_array(items[k])
		flat_progress.append_array(progress[k])
	return [clock, flat_items, flat_progress, held, orders, PackedInt32Array(raw_scores), PackedInt32Array(served), working]


@rpc("authority", "call_remote", "reliable")
func _rpc_state(server_clock: float, flat_items: PackedStringArray, flat_progress: PackedFloat32Array,
		new_held: Dictionary, new_orders: Array, scores: PackedInt32Array, new_served: PackedInt32Array,
		new_working: Dictionary) -> void:
	if not _running and not _game_over and not _practice.running:
		_begin_round() # als neu gemeldet, aber zu spät für eine Probe
	var count := stations.size()
	for k in members.size():
		for s in count:
			if k * count + s < flat_items.size():
				var value := flat_progress[k * count + s]
				var limit := SNAP_STOVE if stations[s]["type"] == R.Station.STOVE else SNAP_BOARD
				if items[k][s] != flat_items[k * count + s] or absf(value - shown_progress[k][s]) > limit:
					shown_progress[k][s] = value
				items[k][s] = flat_items[k * count + s]
				progress[k][s] = value
	working = new_working
	held = new_held
	orders = new_orders
	for k in mini(scores.size(), raw_scores.size()):
		raw_scores[k] = scores[k]
		served[k] = new_served[k]
	# Uhr nachziehen: kleine Abweichungen weich, große sofort (die Schollen folgen ihr ohne Sprung)
	if absf(server_clock - clock) > 0.5:
		clock = server_clock
	else:
		clock = lerpf(clock, server_clock, 0.2)


## Nur Client: Fortschritt auf Brettern und Herden bis zum nächsten Paket weiterrechnen, so schnell wie der Server.
## Fertig wird etwas erst, wenn der Server es sagt; bis dahin bleibt der Balken knapp davor stehen.
func _predict(delta: float) -> void:
	var hands := {} # Vector2i(Küche, Station) -> wie viele dort schneiden
	for id: int in working:
		if kitchen_of.has(id):
			var spot := Vector2i(kitchen_of[id], working[id])
			hands[spot] = int(hands.get(spot, 0)) + 1
	for k in members.size():
		for s in stations.size():
			var type: int = stations[s]["type"]
			if type != R.Station.BOARD and type != R.Station.STOVE:
				continue
			var item: String = items[k][s]
			var rate := 0.0
			var cap := 0.0
			if type == R.Station.BOARD and R.chopped(item) != "":
				rate = hands.get(Vector2i(k, s), 0) / R.CHOP_TIME
				cap = 0.99
			elif type == R.Station.STOVE and R.COOK.has(R.ingredient_of(item)) and R.state_of(item) != "v":
				rate = 1.0
				cap = (R.COOK_TIME if R.state_of(item) == "r" else R.COOK_TIME + R.BURN_TIME) - 0.05
			var before: float = shown_progress[k][s]
			progress[k][s] = maxf(progress[k][s], minf(progress[k][s] + rate * delta, cap))
			var next := lerpf(before + rate * delta, progress[k][s], 1.0 - exp(-10.0 * delta))
			# Solange es weitergeht, nie rückwärts: Ist der Balken voraus, wartet er kurz
			shown_progress[k][s] = maxf(before, minf(next, cap)) if rate > 0.0 else next


## Fortschritt für Balken und Pfanne.
func bar_progress(k: int, s: int) -> float:
	return progress[k][s] if is_server() else shown_progress[k][s]


## Station, an der dieser Spieler gerade schneidet, oder -1. Die eigene Figur hackt sofort los und hört sofort auf.
func chopping_at(id: int) -> int:
	if not kitchen_of.has(id):
		return -1
	var s: int = working.get(id, -1)
	if id == local_id():
		s = _own_work[0] if float(_own_work[1]) > clock else -1
	return s if s >= 0 and R.chopped(items[kitchen_of[id]][s]) != "" else -1


## Eigene Figur schneidet an Station s (alle 0,12 s melden).
func _work(s: int) -> void:
	_work_timer = 0.12
	_own_work = [s, clock + 0.2]
	rpc_server(&"_rpc_work", s)


@rpc("authority", "call_remote", "reliable")
func _rpc_event(kind: String, k: int, recipe: int, points: int, id: int) -> void:
	_on_event(kind, k, recipe, points, id)


@rpc("authority", "call_remote", "reliable")
func _rpc_bonk(id: int, dir: Vector3) -> void:
	_on_bonk(id, dir)


@rpc("authority", "call_remote", "reliable")
func _rpc_player_left(id: int) -> void:
	_remove_player(id)


@rpc("authority", "call_remote", "reliable")
func _rpc_game_over(fair: Array) -> void:
	_on_game_over(fair)


func _remove_player(id: int) -> void:
	held.erase(id)
	_workers.erase(id)
	working.erase(id)
	if _podium.has(id):
		_podium[id].queue_free()
		_podium.erase(id)
	if kitchen_of.has(id):
		members[kitchen_of[id]].erase(id)
		kitchen_of.erase(id)
	_held_nodes.erase(id)
	_held_tags.erase(id)
	_avatars.remove(id)


## Punkte je Küche mit Ausgleich für ungleich große Küchen (Größe beim Start).
func fair_scores() -> Array[int]:
	var result: Array[int] = []
	for k in members.size():
		result.append(R.fair_score(raw_scores[k], sizes[k], biggest))
	return result


func _end_game() -> void:
	if _game_over or not is_server():
		return
	var fair := fair_scores()
	for k in members.size():
		if not members[k].is_empty():
			report_record(members[k], served[k])
	_send_state() # letzter Stand vor dem Ende, damit alle dasselbe Ergebnis sehen
	_on_game_over(fair)
	rpc_clients(&"_rpc_game_over", fair)
	var ranking: Array
	if is_team_mode():
		ranking = make_team_ranking(fair)
	else:
		var by_player := {}
		for k in members.size():
			for id: int in members[k]:
				by_player[id] = fair[k]
		ranking = make_ranking(by_player)
	_finale.play(ranking, _final_note(fair), FINALE_TIME)


## Zeile unter dem Namen im Schlussbild: Punkte der besten Küche, bei nur einer auch ihre Gerichte.
func _final_note(fair: Array[int]) -> Dictionary:
	var best: int = fair.max()
	if fair.count(best) == 1:
		var dishes := served[fair.find(best)]
		return Loc.msg_n("Feierabend! %d Punkte mit %d Gericht", "Feierabend! %d Punkte mit %d Gerichten", dishes, [best, dishes])
	return Loc.msg("Feierabend! %d Punkte", [best])


# --- Probe ---------------------------------------------------------------------------------

## Nur die eigene Küche auf dem eigenen Rechner: ein Teller mit Brötchen steht bereit, alles andere wie sonst.
func _on_practice_began() -> void:
	if _running:
		_running = false
		clock = 0.0
		_floe_clock = 0.0
		_message_time = 0.0
		_help.clear()
	var own := _avatars.local_avatar
	if own == null or not kitchen_of.has(own.player_id):
		return
	own.controls_enabled = true
	_practice_pause = 0.0
	_practice_reset()


func _practice_reset() -> void:
	_clear_kitchens()
	var k: int = kitchen_of[local_id()]
	items[k][_practice_plate_spot()] = PRACTICE_PLATE
	orders[k] = [[PRACTICE_RECIPE, 1000.0, 1000.0]] # die Küche steht still, also auch die Geduld


## Ablage neben den Brettern vorne links, für jeden dieselbe (jeder sieht nur seine).
func _practice_plate_spot() -> int:
	for s in stations.size():
		if stations[s]["type"] == R.Station.PLATES:
			return s + 1
	return 0


## Alles von den Stationen und aus den Händen.
func _clear_kitchens() -> void:
	for k in items.size():
		items[k].fill("")
		progress[k].fill(0.0)
		shown_progress[k].fill(0.0)
		orders[k] = []
	for id: int in held:
		held[id] = ""
	working = {}
	_own_work = [-1, 0.0]


func _practice_tick(delta: float) -> void:
	_check_fall(delta)
	var own := _avatars.local_avatar
	if _respawn_wait > 0.0: # ins Wasser gefallen: wie sonst ist weg, was man trägt
		held[local_id()] = ""
	if own == null or own.bot or _camera == null or not kitchen_of.has(own.player_id):
		return
	_local_input(delta)
	_practice_pause = maxf(0.0, _practice_pause - delta)
	var next := _practice_next() if _practice_pause <= 0.0 else [-1, ""]
	var node: Node3D = (_kitchens[_cam_kitchen]["stations"][next[0]] as Node3D).get_parent() if next[0] >= 0 and next[0] != _target else null # steht man davor, sagt die Station selbst, was geht
	if node != _practice_mark:
		if is_instance_valid(_practice_mark):
			_help.remove_marker(_practice_mark)
		_practice_mark = node
		if node:
			_help.add_marker(node, "▼", Color(1.0, 0.85, 0.35), 1.9, true, 2.2)
	# Vor der Station steht dasselbe schon an ihr (_update_highlight)
	_help.step(next[1] if next[0] != _target else "")


## Nächster Schritt des Probegerichts: [Station, Satz]. Folgt dem, was gerade wo liegt, auch wenn man es anders anfängt.
func _practice_next() -> Array:
	var id := local_id()
	var k: int = kitchen_of[id]
	var row: Array = items[k]
	var hand: String = held.get(id, "")
	var any := func(_s: int) -> bool: return true
	if R.recipe_of(hand) == PRACTICE_RECIPE:
		return [_nearest(id, R.Station.SERVE, any), "Fertig: Ab zur Ausgabe!"] # loc
	if hand == "kaese:r":
		return [_nearest(id, R.Station.BOARD, func(s: int) -> bool: return row[s] == ""), "Leg ihn aufs Brett: {interact}"] # loc
	if hand == "kaese:g" and row.has(PRACTICE_PLATE):
		return [row.find(PRACTICE_PLATE), "Leg ihn auf den Teller: {interact}"] # loc
	if hand == PRACTICE_PLATE and row.has("kaese:g"):
		return [row.find("kaese:g"), "Käse auf den Teller: {interact}"] # loc
	if hand != "": # etwas anderes: erst einmal weg damit
		return [_nearest(id, R.Station.COUNTER, func(s: int) -> bool: return row[s] == ""), "Stell das kurz ab: {interact}"] # loc
	var done := R.make_plate(R.RECIPES[PRACTICE_RECIPE]["parts"])
	if row.has(done):
		return [row.find(done), "Nimm den Teller: {interact}"] # loc
	if row.has("kaese:g"):
		return [row.find("kaese:g"), "Nimm den Käse: {interact}"] # loc
	if row.has("kaese:r"):
		var s := row.find("kaese:r")
		if stations[s]["type"] == R.Station.BOARD:
			return [s, "{primary} halten: schneiden!"] # loc
		return [s, "Nimm den Käse: {interact}"] # loc
	if not row.has(PRACTICE_PLATE): # der Teller landete im Müll
		row[_practice_plate_spot()] = PRACTICE_PLATE
	return [_nearest(id, R.Station.CRATE, func(s: int) -> bool: return stations[s]["extra"] == "kaese"), "Hol Käse: {interact}"] # loc


## {interact} in der Probe: dieselben Regeln wie auf dem Server, nur für den eigenen Rechner.
func _practice_use(s: int) -> void:
	var id := local_id()
	var k: int = kitchen_of[id]
	var hand: String = held.get(id, "")
	if stations[s]["type"] == R.Station.SERVE:
		if R.recipe_of(hand) != PRACTICE_RECIPE:
			if R.is_plate(hand) and not R.plate_parts(hand).is_empty():
				_on_event("wrong", k, R.recipe_of(hand), 0, id)
			return
		_celebrate(k, PRACTICE_RECIPE, id)
		_practice.verdict(true, "Serviert! Fleisch brätst du genauso auf dem Herd.") # loc
		_practice.done()
		_practice_pause = Practice.VERDICT_TIME
		_practice_reset() # wer mag, kocht noch eins
		return
	var result := R.use(stations[s]["type"], items[k][s], hand, stations[s]["extra"])
	if result[0] != items[k][s]:
		progress[k][s] = 0.0
		shown_progress[k][s] = 0.0
	items[k][s] = result[0]
	held[id] = result[1]


func _practice_chop(s: int, delta: float) -> void:
	var k: int = kitchen_of[local_id()]
	if R.chopped(items[k][s]) == "":
		return
	_own_work = [s, clock + 1.0]
	progress[k][s] += delta / R.CHOP_TIME
	shown_progress[k][s] = progress[k][s]
	if progress[k][s] >= 1.0:
		items[k][s] = R.chopped(items[k][s])
		progress[k][s] = 0.0
		shown_progress[k][s] = 0.0


## Küche leer, alle am Startplatz, dann beginnt die echte Runde.
func _on_practice_ended(real: bool) -> void:
	if is_instance_valid(_practice_mark):
		_help.remove_marker(_practice_mark)
	_practice_mark = null
	_help.step("")
	_clear_kitchens()
	_respawn_wait = 0.0
	_message_time = 0.0
	if not real:
		return
	var own := _avatars.local_avatar
	if own and kitchen_of.has(own.player_id):
		var spots := R.spawn_spots()
		var k: int = kitchen_of[own.player_id]
		own.teleport(R.kitchen_origin(k, members.size()) + spots[_home_slot % spots.size()], 0.0)
	_begin_round()


# --- Ereignisse auf allen Rechnern ---------------------------------------------------------

func _on_event(kind: String, k: int, recipe: int, points: int, id: int) -> void:
	var mine := k == _cam_kitchen
	var dish := tr(R.RECIPES[recipe]["name"]) if recipe >= 0 else ""
	match kind:
		"served":
			_celebrate(k, recipe, id)
			if mine:
				_add_feed(tr("%s serviert: +%d") % [dish, points], Color(0.6, 1.0, 0.6))
				Sfx.play("richtig", -12.0) # die Klingel (_celebrate) ist die Hauptsache
				_help.explain_once("serviert", tr("Serviert! Je schneller, desto mehr Trinkgeld."))
			else:
				_add_feed("%s: %s (+%d)" % [_kitchen_name(k), dish, points], Color(0.85, 0.85, 0.85))
		"expired":
			if mine:
				_add_feed(tr("%s ist verfallen: %d") % [dish, points], Color(1.0, 0.5, 0.4))
				Sfx.play("falsch", -6.0)
				_help.explain_once("verfallen", tr("Bestellung verfallen: %d Punkte! Der Balken links zeigt, wie lange ein Gast wartet.") % points)
		"wrong":
			if id == local_id():
				_show_message(tr("%s hat niemand bestellt!") % dish if recipe >= 0 else tr("Das ist kein fertiges Gericht!"), 1.6)
				Sfx.play("daneben", -4.0)


## Serviert: Konfetti und Lichtring an der Ausgabe, die Zuschauer der Küche jubeln.
func _celebrate(k: int, recipe: int, id: int) -> void:
	if _fx == null or k < 0 or k >= _kitchens.size():
		return
	_scenery.cheer(k)
	var at := station_world(k, stations.size() - 1)
	var avatar := _avatars.get_avatar(id)
	var best := INF
	for s in stations.size():
		if stations[s]["type"] != R.Station.SERVE:
			continue
		var spot := station_world(k, s)
		var far: float = avatar.global_position.distance_to(spot) if avatar else float(s)
		if far < best:
			best = far
			at = spot
	at.y = 1.05
	if _cook_fx and k == _cam_kitchen:
		_cook_fx.bell(at)
	_fx.ring(at, Color(0.5, 1.0, 0.6), 1.8)
	_fx.confetti(at, R.RECIPES[recipe]["parts"].map(func(p: String) -> Color: return Look.hand_color(p)) if recipe >= 0 else [], 30, 0.8)


func _on_bonk(id: int, dir: Vector3) -> void:
	var avatar := _avatars.get_avatar(id)
	if avatar == null:
		return
	if _camera:
		Sfx.play_at("tung_schlag", avatar.global_position, -2.0)
	if avatar.is_local:
		avatar.knockback(dir * 9.0 + Vector3.UP * 4.0)
		_show_message("Sahur hat dich erwischt!", 1.4)
	if kitchen_of.get(id, -1) == _cam_kitchen:
		_add_feed(tr("Sahur erwischt %s!") % get_player_name(id), Color(1.0, 0.75, 0.4))


func _on_game_over(fair: Array) -> void:
	_running = false
	_game_over = true
	working = {}
	if _cook_fx:
		_cook_fx.stop()
	_help.clear()
	for held_tag: Variant in _held_tags.values():
		if is_instance_valid(held_tag):
			(held_tag as Label3D).visible = false
	if _prompt:
		_prompt.visible = false
	if _highlight:
		_highlight.visible = false
	_update_guidance("")
	if _center_label:
		_center_label.visible = true
	NetworkManager.log_info("Küchen-Ende (%s): Punkte %s, Gerichte %s" % [R.KITCHEN_NAMES[variant], fair, served])
	for avatar: PlayerAvatar in _avatars.avatars.values():
		avatar.controls_enabled = false
	var best: int = fair.max() if not fair.is_empty() else 0
	for k in members.size():
		if k < fair.size() and fair[k] == best:
			for id: int in members[k]:
				var avatar := _avatars.get_avatar(id)
				if avatar:
					avatar.forced_anim = "cheer"
	if _center_label:
		PartyTheme.make_title(_center_label, 44)
		_hand_label.hide() # sonst ragen sie beim Gleichstand unter das Namensband
		_hint_label.hide()
		_center_label.text = "Feierabend!" # wer gewonnen hat, sagt finale.gd
		_message_time = 99.0
		if fair.count(best) == 1 or not is_team_mode(): # zwei Teams jubeln jedes in seiner Küche, die Kamera bleibt
			_line_up(fair)


## Gruppenbild für das Schlussbild: Die Sieger stehen in ihrer Küche beieinander, mit Blick zur Kamera, sonst wären
## sie über 14 m verstreut. Eigene Figuren auf jedem Rechner, die echten sind so lange unsichtbar (kein Netzverkehr).
func _line_up(fair: Array) -> void:
	var ids: Array[int] = []
	var home := -1
	for k in members.size():
		if k < fair.size() and fair[k] == fair.max() and not members[k].is_empty():
			ids.append_array(members[k])
			home = k if home < 0 else home
	if home < 0:
		return
	# Im Durchgang zwischen den Inseln; bei den Schollen auf der rechten, denn dazwischen ist Wasser
	var middle := R.kitchen_origin(home, members.size()) + Vector3(0, 0, -2.0)
	if variant == R.Kitchen.FLOES:
		middle.x += 2.9 + R.floe_offset(1, floe_time())
	for i in ids.size():
		var row := i / 3 # höchstens drei nebeneinander, dahinter auf Lücke (die Kamera steht etwas seitlich)
		var wide := mini(3, ids.size() - row * 3)
		var figure: Character = CharacterScene.instantiate()
		add_child(figure)
		figure.setup_for_player(ids[i])
		if is_team_mode():
			figure.set_team_color(Teams.team_color(home))
		figure.global_position = middle + Vector3((i % 3 - (wide - 1) / 2.0) * 1.35 + (0.95 if row == 1 else 0.0), 0, -1.15 * row)
		figure.rotation.y = PI
		figure.anim = "cheer"
		_podium[ids[i]] = figure
		var avatar := _avatars.get_avatar(ids[i])
		if avatar:
			avatar.hide_model = true
			avatar.character.hide() # sofort, sonst weicht die Kamera ihr noch aus


func _kitchen_name(k: int) -> String:
	if is_team_mode():
		return tr(Teams.team_name(k))
	if k < members.size() and not members[k].is_empty():
		return get_player_name(members[k][0])
	return tr("Küche %d") % (k + 1)


# --- Bewegung der Küche ---------------------------------------------------------------------

## Zeit, nach der die Schollen stehen. Die Uhr des Servers springt nie, die eines Clients schon (_rpc_state).
func floe_time() -> float:
	return clock if is_server() else _floe_clock


## Nur Client: Die Uhr der Schollen folgt clock. Stellt der Server clock, holt sie das mit höchstens
## FLOE_CATCH_UP-fachem Tempo ein (bzw. wartet), statt zu springen: Rückt eine Scholle auf einmal weiter,
## gibt sie dem, der gerade abspringt, dieses Tempo mit und schleudert ihn durch die Küche.
func _move_floe_clock(delta: float) -> void:
	_floe_clock += clampf(clock - _floe_clock, 0.0, delta * FLOE_CATCH_UP)


func _move_kitchens() -> void:
	if variant == R.Kitchen.FLOES:
		for kitchen: Dictionary in _kitchens:
			for side: int in kitchen["bodies"]:
				var body: Node3D = kitchen["bodies"][side]
				body.position.x = R.floe_offset(side, floe_time())


## Laster: Kurven und Bremsungen schubsen die eigene Figur (jeder Rechner für seine).
func _apply_truck_events() -> void:
	if variant != R.Kitchen.TRUCK:
		return
	while _truck_index < _truck_events.size() and float(_truck_events[_truck_index][0]) <= clock:
		var event: Array = _truck_events[_truck_index]
		_truck_index += 1
		if clock - float(event[0]) > 1.0:
			continue # verpasst (Uhr gesprungen)
		_last_push = float(event[0])
		var own := _avatars.local_avatar
		if own and own.controls_enabled:
			var dir: Vector3 = event[1]
			own.knockback(dir * 7.5 + Vector3.UP * 2.5)
		if _camera:
			Sfx.play("reifen", -6.0)


func _check_fall(delta: float) -> void:
	var own := _avatars.local_avatar
	if own == null or not kitchen_of.has(own.player_id):
		return
	if own.global_position.y > FALL_Y:
		_respawn_wait = 0.0
		return
	if _respawn_wait == 0.0:
		Sfx.play("platsch", -2.0)
		_show_message("Platsch! Was du getragen hast, ist weg.", 1.6)
	_respawn_wait += delta
	if _respawn_wait < 1.2:
		return
	_respawn_wait = 0.0
	var k: int = kitchen_of[own.player_id]
	var spots := R.spawn_spots()
	var spot: Vector3 = spots[members[k].find(own.player_id) % spots.size()]
	if variant == R.Kitchen.FLOES:
		spot.x += R.floe_offset(-1 if spot.x < 0.0 else 1, floe_time())
	own.teleport(R.kitchen_origin(k, members.size()) + spot + Vector3(0, 0.5, 0), 0.0)


# --- Eingabe ----------------------------------------------------------------------------------

func _local_input(delta: float) -> void:
	var own := _avatars.local_avatar
	own.camera_yaw = 0.0
	_target = _find_target(own)
	_update_highlight()
	_update_guidance(held.get(own.player_id, ""))
	if not own.controls_enabled or GameManager.local_menu_open:
		return
	if _practice.running:
		_own_work = [-1, 0.0]
		if _target >= 0 and Input.is_action_just_pressed("interact"):
			_practice_use(_target)
		elif _target >= 0 and Input.is_action_pressed("primary") and stations[_target]["type"] == R.Station.BOARD:
			_practice_chop(_target, delta)
		return
	if _target >= 0 and Input.is_action_just_pressed("interact"):
		rpc_server(&"_rpc_use", _target)
	_work_timer -= delta
	if _target >= 0 and Input.is_action_pressed("primary") and stations[_target]["type"] == R.Station.BOARD \
			and _work_timer <= 0.0:
		_work(_target)


## Station vor der eigenen Figur (oder -1).
func _find_target(own: PlayerAvatar) -> int:
	var k: int = kitchen_of.get(own.player_id, -1)
	if k < 0:
		return -1
	var forward := Vector3(-sin(own.facing), 0, -cos(own.facing))
	var probe := own.global_position + forward * 0.85
	var best := -1
	var best_d := 1.25
	for s in stations.size():
		var pos := station_world(k, s)
		var flat_own := Vector2(pos.x - own.global_position.x, pos.z - own.global_position.z).length()
		if flat_own > R.REACH:
			continue
		var d := Vector2(pos.x - probe.x, pos.z - probe.z).length()
		if d < best_d:
			best_d = d
			best = s
	return best


## Echte Runde oder Probe?
func _is_cooking() -> bool:
	return _running or _practice.running


func _update_highlight() -> void:
	if _highlight == null:
		return
	var k := _cam_kitchen
	_highlight.visible = _target >= 0 and _is_cooking()
	_prompt.visible = _highlight.visible
	if _highlight.visible:
		_highlight.global_position = station_world(k, _target) + Vector3(0, 1.12, 0)
		var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 1000.0 * 6.0)
		var own := _avatars.local_avatar
		var hand: String = held.get(own.player_id, "") if own else ""
		var lines := _prompt_lines(_target, hand)
		# Gelb: hier passiert etwas, grau: hier geht gerade nichts
		var m := _highlight.material_override as StandardMaterial3D
		var color := Color(1.0, 0.95, 0.4) if lines[1] else Color(0.55, 0.55, 0.6)
		m.albedo_color = color
		m.emission = color
		m.emission_energy_multiplier = (0.6 + pulse) if lines[1] else 0.3
		# Steht man hinter der Station (von der Kamera aus), knapp über der Arbeitsplatte, also unter
		# den Schildern über der eigenen Figur; steht man davor, liegen Platte und Kopf im Bild auf
		# gleicher Höhe, dann über den Schildern (Name, Hand).
		var st := station_world(k, _target)
		var in_front := own != null and own.global_position.z > st.z + 0.3
		_prompt.global_position = st + Vector3(0, 2.2 if in_front else 1.3, 0)
		_prompt.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM if in_front else VERTICAL_ALIGNMENT_TOP
		_prompt.offset = Vector2(0, 30 if in_front else 0)
		_prompt.text = lines[0]
		_prompt.modulate = Color(1.0, 0.95, 0.55) if lines[1] else Color(0.8, 0.8, 0.82)


## Hinweis für Station s mit dieser Hand: [Text, geht hier etwas?]. Die Tasten („E: Tomate
## nehmen“, „Linksklick halten: schneiden“); geht nichts, der Name der Station und der Grund.
func _prompt_lines(s: int, hand: String) -> Array:
	var item: String = items[_cam_kitchen][s]
	var type: int = stations[s]["type"]
	var lines: Array[String] = []
	var action := R.action_text(type, item, hand, stations[s]["extra"])
	var work := R.work_text(type, item)
	if action != "" and not (_practice.running and work != ""): # in der Probe nur, was dran ist: schneiden
		lines.append(Keybinds.fill("{interact}: ") + action)
	if work != "":
		lines.append(Keybinds.fill("{primary} ") + work)
	var possible := not lines.is_empty()
	if not possible:
		lines.append(_station_text(s))
		var why := R.blocked_text(type, item, hand)
		if why != "":
			lines.append(why)
	return ["\n".join(lines), possible]


## Blaue Rahmen um die Stationen der eigenen Küche, die zu dem passen, was man trägt.
func _update_guidance(hand: String) -> void:
	if _suggest_mat == null or _cam_kitchen >= _kitchens.size():
		return
	var row: Array = items[_cam_kitchen]
	var key := "%s|%s" % [hand, ",".join(row)] if _is_cooking() else ""
	if key != _suggest_key:
		_suggest_key = key
		var frames: Array = _kitchens[_cam_kitchen]["frames"]
		for s in mini(frames.size(), stations.size()):
			var on := _is_cooking() and R.suggested(stations[s]["type"], row[s], hand, stations[s]["extra"])
			(frames[s] as Node3D).visible = on
	_suggest_mat.emission_energy_multiplier = 0.9 + 0.7 * (0.5 + 0.5 * sin(Time.get_ticks_msec() / 1000.0 * 4.0))


# --- Bot --------------------------------------------------------------------------------------

## Ablage, auf der dieser Bot seine Teller baut (je Spieler in der Küche eine andere).
func _pick_assembly(id: int) -> int:
	var k: int = kitchen_of.get(id, 0)
	var counters: Array[int] = []
	# Erst die Insel und vorne rechts (nah an Ausgabe und Herd), dann der Rest
	for s in stations.size():
		if stations[s]["type"] == R.Station.COUNTER:
			counters.append(s)
	counters.sort_custom(func(a: int, b: int) -> bool:
		var pa: Vector3 = stations[a]["pos"]
		var pb: Vector3 = stations[b]["pos"]
		return absf(pa.z) + pa.x * -0.2 < absf(pb.z) + pb.x * -0.2)
	var slot: int = maxi(0, members[k].find(id))
	return counters[slot % counters.size()]


func _bot_tick(delta: float) -> void:
	var own := _avatars.local_avatar
	if not own.controls_enabled:
		return
	_bot_use_wait -= delta
	_bot_timer -= delta
	if _bot_timer <= 0.0:
		_bot_timer = BotLevel.reaction(0.25)
		var plan := _bot_decide(own.player_id)
		_bot_goal = plan[0]
		_bot_action = plan[1]
	if _bot_goal < 0:
		return
	var k: int = kitchen_of[own.player_id]
	var st := station_world(k, _bot_goal)
	var dist := Vector2(st.x - own.global_position.x, st.z - own.global_position.z).length()
	if dist > R.REACH - 0.35:
		return
	if _bot_action == "use" and _bot_use_wait <= 0.0:
		_bot_use_wait = BotLevel.reaction(0.45)
		rpc_server(&"_rpc_use", _bot_goal)
		_bot_timer = minf(_bot_timer, 0.15)
	elif _bot_action == "work":
		_work_timer -= delta
		if _work_timer <= 0.0:
			_work(_bot_goal)


## [Station, "use" | "work" | "wait"] für den Bot (-1 = nichts zu tun).
func _bot_decide(id: int) -> Array:
	var k: int = kitchen_of[id]
	var hand: String = held.get(id, "")
	var row: Array = items[k]
	var open: Array = orders[k].duplicate()
	open.sort_custom(func(a: Array, b: Array) -> bool: return float(a[1]) < float(b[1]))
	var slot: int = maxi(0, members[k].find(id))
	var recipe: int = open[slot % open.size()][0] if not open.is_empty() else -1
	var wanted: Array = R.RECIPES[recipe]["parts"] if recipe >= 0 else []
	var ordered := open.map(func(o: Array) -> int: return o[0])
	var asm := _bot_asm
	if R.is_plate(hand):
		var done := R.recipe_of(hand)
		if done >= 0 and ordered.has(done):
			return [_nearest(id, R.Station.SERVE, func(_s: int) -> bool: return true), "use"]
		var useful := R.plate_parts(hand).all(func(p: String) -> bool: return wanted.has(p))
		if not useful:
			return [_nearest(id, R.Station.TRASH, func(_s: int) -> bool: return true), "use"]
		if row[asm] == "":
			return [asm, "use"]
		return [_nearest(id, R.Station.COUNTER, func(s: int) -> bool: return row[s] == ""), "use"]
	if hand != "":
		if R.chopped(hand) != "":
			var board := _nearest(id, R.Station.BOARD, func(s: int) -> bool: return row[s] == "")
			return [board, "use"] if board >= 0 else [_nearest(id, R.Station.TRASH, func(_s: int) -> bool: return true), "use"]
		if hand == "fleisch:r":
			var stove := _nearest(id, R.Station.STOVE, func(s: int) -> bool: return row[s] == "")
			return [stove, "use"] if stove >= 0 else [_nearest(id, R.Station.TRASH, func(_s: int) -> bool: return true), "use"]
		if R.READY.has(hand):
			if R.is_plate(row[asm]) and R.can_add(row[asm], hand) and wanted.has(hand):
				return [asm, "use"]
			if row[asm] == "" and wanted.has(hand):
				return [_nearest(id, R.Station.PLATES, func(_s: int) -> bool: return true), "use"]
		return [_nearest(id, R.Station.TRASH, func(_s: int) -> bool: return true), "use"]
	# Hände frei
	var burnt := _nearest(id, R.Station.STOVE, func(s: int) -> bool: return row[s] == "fleisch:v")
	if burnt >= 0:
		return [burnt, "use"]
	if recipe < 0:
		return [-1, "wait"]
	var plate: String = row[asm]
	if plate == "":
		return [_nearest(id, R.Station.PLATES, func(_s: int) -> bool: return true), "use"]
	if not R.is_plate(plate):
		return [asm, "use"]
	var done := R.recipe_of(plate)
	if done >= 0 and ordered.has(done):
		return [asm, "use"]
	var parts := R.plate_parts(plate)
	if not parts.all(func(p: String) -> bool: return wanted.has(p)):
		return [asm, "use"] # falscher Teller: aufnehmen und leeren
	var missing := ""
	for part: String in wanted:
		if not parts.has(part):
			missing = part
			break
	if missing == "":
		return [asm, "use"]
	# Liegt das Fehlende schon fertig irgendwo?
	var ready := -1
	var ready_d := INF
	for s in stations.size():
		if s != asm and row[s] == missing:
			var d := _distance_to(id, k, s)
			if d < ready_d:
				ready_d = d
				ready = s
	if ready >= 0:
		return [ready, "use"]
	var ing := R.ingredient_of(missing)
	if R.CHOP.has(ing):
		var board := _nearest(id, R.Station.BOARD, func(s: int) -> bool: return row[s] == ing + ":r")
		if board >= 0:
			return [board, "work"]
	if R.COOK.has(ing):
		var stove := _nearest(id, R.Station.STOVE, func(s: int) -> bool: return row[s] == ing + ":r")
		if stove >= 0:
			return [stove, "wait"]
	return [_nearest(id, R.Station.CRATE, func(s: int) -> bool: return stations[s]["extra"] == ing), "use"]


func _nearest(id: int, type: int, ok: Callable) -> int:
	var k: int = kitchen_of[id]
	var best := -1
	var best_d := INF
	for s in stations.size():
		if stations[s]["type"] == type and ok.call(s):
			var d := _distance_to(id, k, s)
			if d < best_d:
				best_d = d
				best = s
	return best


func _distance_to(id: int, k: int, s: int) -> float:
	var avatar := _avatars.get_avatar(id)
	var pos := avatar.global_position if avatar else Vector3.ZERO
	var st := station_world(k, s)
	var d := Vector2(st.x - pos.x, st.z - pos.z).length()
	# Andere Scholle: Umweg über den Spalt
	if variant == R.Kitchen.FLOES:
		var origin := R.kitchen_origin(k, members.size())
		if signf(pos.x - origin.x) != float(stations[s]["side"]):
			d += 4.0
	return d


## Wohin der Bot läuft (Weltrichtung x/z). Weicht der Insel aus und wartet am Schollenspalt.
func _bot_brain(pos: Vector3) -> Vector2:
	if _bot_goal < 0:
		return Vector2.ZERO
	var own := _avatars.local_avatar
	var k: int = kitchen_of.get(own.player_id, 0)
	var origin := R.kitchen_origin(k, members.size())
	var p := pos - origin
	var st: Dictionary = stations[_bot_goal]
	var target: Vector3 = st["pos"]
	if variant == R.Kitchen.FLOES:
		target.x += R.floe_offset(st["side"], floe_time())
	# Wo man davor steht
	if target.z < -3.0:
		target.z = -3.35
	elif target.z > 3.0:
		target.z = 3.35
	else:
		target.z = 1.15 if p.z >= 0.0 else -1.15
	var goal := target
	# Schollen: auf die andere Seite nur, wenn der Spalt zu ist
	if variant == R.Kitchen.FLOES:
		var gap := R.floe_gap(floe_time())
		var my_side := -1 if p.x < 0.0 else 1
		if my_side != int(st["side"]):
			var edge := Vector3(my_side * (gap / 2.0 + 0.7), 0, clampf(target.z, -3.3, 3.3))
			if Vector2(p.x - edge.x, p.z - edge.z).length() > 0.5:
				goal = edge
			elif gap > 0.35:
				return Vector2.ZERO
	# Insel im Weg: über einen Durchgang
	if p.z * goal.z < 0.0 and absf(p.z) > 0.7 and absf(goal.z) > 0.7:
		var cross_x := lerpf(p.x, goal.x, absf(p.z) / (absf(p.z) + absf(goal.z)))
		if absf(cross_x) > 1.6 and absf(cross_x) < 5.6:
			var best := Vector3.ZERO
			var best_cost := INF
			for x: float in [-6.3, -0.9, 0.9, 6.3]:
				if variant == R.Kitchen.FLOES and signf(x) != signf(p.x):
					continue
				var wp := Vector3(x, 0, 0)
				var cost := Vector2(wp.x - p.x, wp.z - p.z).length() + Vector2(goal.x - wp.x, goal.z - wp.z).length()
				if cost < best_cost:
					best_cost = cost
					best = wp
			goal = best
	var dir := Vector2(goal.x - p.x, goal.z - p.z)
	if dir.length() < 0.25:
		return Vector2.ZERO
	# Festgefahren? Kurz seitlich ausweichen
	var dt := get_process_delta_time()
	if _bot_side_step > 0.0:
		_bot_side_step -= dt
		return _bot_side_dir
	if pos.distance_to(_bot_last_pos) < 0.02:
		_bot_stuck += dt
	else:
		_bot_stuck = 0.0
	_bot_last_pos = pos
	if _bot_stuck > 0.8:
		_bot_stuck = 0.0
		_bot_side_step = 0.5
		_bot_side_dir = dir.normalized().rotated(PI / 2.0 * (1.0 if randf() < 0.5 else -1.0))
		return _bot_side_dir
	return dir.normalized() * minf(1.0, dir.length() + 0.3)


# --- Optik ------------------------------------------------------------------------------------

func _build_world() -> void:
	var count := members.size()
	_scenery = Scenery.new()
	add_child(_scenery)
	_scenery.build(variant, count, $WorldEnvironment, $Sun)
	# Umgebung
	match variant:
		R.Kitchen.FLOES:
			pass # das Meer kommt aus der Kulisse
		R.Kitchen.TRUCK:
			Look.box(_world, Vector3(0, -2.0, 0), Vector3(400, 0.2, 80 + count * R.KITCHEN_SPACING),
					SurfaceMaterial.make(Color(0.5, 0.66, 0.32), SurfaceMaterial.Kind.GRASS))
		_:
			Look.box(_world, Vector3(0, -0.6, 0), Vector3(120, 0.2, 60 + count * R.KITCHEN_SPACING),
					SurfaceMaterial.make(Color(0.5, 0.66, 0.32), SurfaceMaterial.Kind.GRASS))
	if not NetworkManager.is_dedicated_server():
		_suggest_mat = Look.glow_mat(Look.SUGGEST_COLOR, 1.2)
	for k in count:
		_build_kitchen(k, count)
	# Markierung der Station vor einem
	if not NetworkManager.is_dedicated_server():
		_highlight = MeshInstance3D.new()
		var plane := BoxMesh.new()
		plane.size = Vector3(1.04, 0.02, 1.04)
		_highlight.mesh = plane
		_highlight.material_override = Look.glow_mat(Color(1.0, 0.95, 0.4), 1.0)
		_highlight.visible = false
		_world.add_child(_highlight)
		_prompt = Look.tag(_world, Vector3.ZERO, 40, 0.0009)
		_prompt.visible = false


func _build_kitchen(k: int, count: int) -> void:
	var root := Node3D.new()
	root.name = "Kitchen%d" % k
	root.position = R.kitchen_origin(k, count)
	_world.add_child(root)
	var color := Teams.team_color(k) if is_team_mode() else NetworkManager.get_player_color(members[k][0])
	var floor_mat := Look.floor_material(variant)
	var bodies := {}
	if variant == R.Kitchen.FLOES:
		for side in [-1, 1]:
			var body := AnimatableBody3D.new()
			body.sync_to_physics = true
			root.add_child(body)
			Look.build_kitchen_body(body, side, floor_mat, true, variant)
			bodies[side] = body
	else:
		var body := StaticBody3D.new()
		root.add_child(body)
		Look.build_kitchen_body(body, 0, floor_mat, false, variant)
		bodies[-1] = body
		bodies[1] = body
		if variant == R.Kitchen.TRUCK:
			var truck := Node3D.new()
			root.add_child(truck)
			Scenery.truck(truck, color)
			_trucks.append(truck)
			_road_scrolls.append(Look.build_road(root))
		else:
			Scenery.room(root, color)
	var nodes: Array[Node3D] = []
	var bars: Array[Node3D] = []
	var frames: Array[Node3D] = []
	for s in stations.size():
		var side: int = stations[s]["side"]
		var body: Node3D = bodies[side]
		var node := Look.build_station(body, body, stations[s], variant, color)
		nodes.append(node.get_node("Slot"))
		bars.append(Look.make_bar(node, Vector3(0, 1.75, 0)))
		if _suggest_mat:
			frames.append(Look.make_frame(node, _suggest_mat))
	_kitchens.append({ "root": root, "bodies": bodies if variant == R.Kitchen.FLOES else {}, "stations": nodes,
			"bars": bars, "frames": frames, "hobs": stations.map(func(st: Dictionary) -> Node: return null) })
	var hobs: Array = _kitchens[k]["hobs"]
	for s in stations.size():
		if stations[s]["type"] == R.Station.STOVE:
			hobs[s] = (nodes[s].get_parent() as Node3D).get_node("Hob")
	var shown: Array[String] = []
	shown.resize(stations.size())
	shown.fill("")
	_shown.append(shown)
	# Name groß über der Rückwand; die eigene Küche braucht keinen, er läge hinter der Uhr
	_kitchens[k]["sign"] = Look.label(root, Vector3(0, 3.4, -R.HALF_D - 0.6), _kitchen_name(k), 120, color.lightened(0.3))
	if variant == R.Kitchen.SAHUR:
		var sahur: Character = CharacterScene.instantiate()
		root.add_child(sahur)
		TungLook.apply(sahur)
		sahur.set_display_name("Sahur") # noloc
		sahur.position = R.SAHUR_WAIT
		_sahurs.append(sahur)


func _update_items() -> void:
	if _kitchens.is_empty() or NetworkManager.is_dedicated_server():
		return
	for k in _kitchens.size():
		var kitchen: Dictionary = _kitchens[k]
		for s in stations.size():
			var item: String = items[k][s]
			if _shown[k][s] != item:
				_shown[k][s] = item
				var slot: Node3D = kitchen["stations"][s]
				for child in slot.get_children():
					child.queue_free()
				slot.add_child(Look.make_item(item))
			var bar: Node3D = kitchen["bars"][s]
			var type: int = stations[s]["type"]
			if type == R.Station.BOARD:
				Look.set_bar(bar, bar_progress(k, s) if R.chopped(item) != "" else 0.0)
			elif type == R.Station.STOVE:
				var p := bar_progress(k, s)
				var cooking := R.COOK.has(R.ingredient_of(item)) and R.state_of(item) != "v"
				if not cooking:
					Look.set_bar(bar, 0.0)
				elif R.state_of(item) == "r":
					Look.set_bar(bar, p / R.COOK_TIME)
				else:
					# Gar: roter Balken läuft bis zum Anbrennen, blinkt zum Ende
					var left := (p - R.COOK_TIME) / R.BURN_TIME
					Look.set_bar(bar, left, true)
					bar.visible = left < 0.5 or fmod(Time.get_ticks_msec() / 1000.0, 0.4) < 0.25
				var hob: MeshInstance3D = kitchen["hobs"][s]
				if hob:
					_set_hob(hob.material_override as StandardMaterial3D, item, p)
			else:
				bar.visible = false
	for id: int in _held_nodes:
		var hand: String = held.get(id, "")
		if _held_shown.get(id, "") != hand:
			_held_shown[id] = hand
			var node: Node3D = _held_nodes[id]
			for child in node.get_children():
				child.queue_free()
			node.add_child(Look.make_item(hand))
			var avatar := _avatars.get_avatar(id)
			if avatar:
				avatar.character.holds_item = hand != ""
			var held_tag: Variant = _held_tags.get(id)
			if is_instance_valid(held_tag):
				held_tag.text = R.hand_text(hand)
				held_tag.modulate = Look.hand_color(hand)
				held_tag.visible = hand != "" and not _game_over


## Herdplatte und Pfannenrand: aus, brät (orange), gar (grün), brennt gleich an (rot, blinkt),
## verbrannt (dunkelrot). Nur Werte ändern, die Emission ist von Anfang an an.
func _set_hob(m: StandardMaterial3D, item: String, seconds: float) -> void:
	var color := Color(0.3, 0.1, 0.05)
	var energy := 0.0
	var state := R.state_of(item) if R.COOK.has(R.ingredient_of(item)) else ""
	match state:
		"r":
			color = Look.HOB_COOKING
			energy = 1.6
		"b":
			var left := 1.0 - (seconds - R.COOK_TIME) / R.BURN_TIME
			if left > 0.5:
				color = Look.HOB_DONE
				energy = 2.0
			else:
				color = Look.HOB_BURNING
				energy = 2.4 if fmod(Time.get_ticks_msec() / 1000.0, 0.5) < 0.3 else 0.8
		"v":
			color = Color(0.45, 0.05, 0.03)
			energy = 0.4
	m.albedo_color = color
	m.emission = color
	m.emission_energy_multiplier = energy


func _update_sahurs(_delta: float) -> void:
	if variant != R.Kitchen.SAHUR or _sahurs.is_empty():
		return
	var state := R.sahur_state(clock)
	var ahead := R.sahur_state(clock + 0.1)
	for sahur in _sahurs:
		var before := sahur.position
		sahur.position = state[0]
		var move: Vector3 = ahead[0] - state[0]
		if state[1] and move.length() > 0.01:
			sahur.rotation.y = atan2(-move.x, -move.z)
			sahur.anim = "run"
			sahur.move_speed = 1.3
		else:
			sahur.rotation.y = -PI / 2.0
			sahur.anim = "idle"
		if before.distance_to(sahur.position) > 3.0 and _camera:
			Sfx.play("tung_trommel", -8.0)


func _update_camera(delta: float) -> void:
	var own := _avatars.local_avatar
	if own == null or not kitchen_of.has(own.player_id):
		# Zuschauer: Küchen durchschalten
		if Input.is_action_just_pressed("spectate_next"):
			_spectate_index += 1
		elif Input.is_action_just_pressed("spectate_prev"):
			_spectate_index -= 1
		_cam_kitchen = posmod(_spectate_index, maxi(1, members.size()))
	for k in _kitchens.size():
		(_kitchens[k]["sign"] as Label3D).visible = k != _cam_kitchen
	var origin := R.kitchen_origin(_cam_kitchen, members.size())
	var follow := 0.0
	if own and kitchen_of.has(own.player_id):
		follow = clampf((own.global_position.x - origin.x) * 0.3, -2.0, 2.0)
	var shake := Vector3.ZERO
	if variant == R.Kitchen.TRUCK and clock - _last_push < 0.4:
		shake = Vector3(randf_range(-0.1, 0.1), randf_range(-0.08, 0.08), 0)
	var wanted := origin + Vector3(follow, 11.5, 9.6) + shake
	_camera.global_position = _camera.global_position.lerp(wanted, 1.0 - exp(-6.0 * delta))
	_camera.look_at(_camera.global_position + Vector3(0, -11.5, -10.2), Vector3.UP)
	# Laster: Straße fährt vorbei, die Ladefläche wackelt
	for scroll in _road_scrolls:
		scroll.position.x = fposmod(clock * Scenery.SPEED, 10.0)
	_scenery.drive(clock)
	for truck in _trucks:
		var lean := 0.0
		if clock - _last_push < 0.8:
			lean = sin((clock - _last_push) * 18.0) * 0.03 * (1.0 - (clock - _last_push) / 0.8)
		truck.rotation.x = lean + sin(clock * 9.0) * 0.003


# --- HUD --------------------------------------------------------------------------------------

func _build_hud() -> void:
	_fx = Fx.of(self)
	var kit := HudKit.make(self)
	_clock_widget = HudKit.Clock.new(R.KITCHEN_NAMES[variant])
	kit.add(_clock_widget, HudKit.TOP)
	_board = HudKit.Board.new()
	_board.title = "Küchen"
	_board.width = 236.0
	kit.add(_board, HudKit.TOP_RIGHT)
	_center_label = _label(30, Color(1, 0.85, 0.4))
	PartyTheme.make_title(_center_label, 26)
	_center_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_center_label.position = Vector2(-370, -262)
	_center_label.custom_minimum_size = Vector2(740, 0)
	_center_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hud.add_child(_center_label)
	_hand_label = _label(24, Color(0.9, 1.0, 0.9))
	_hand_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_hand_label.position = Vector2(-340, -88)
	_hand_label.custom_minimum_size = Vector2(680, 0)
	var hand_back := PartyTheme.box(Color(PartyTheme.NIGHT, 0.88), PartyTheme.VIOLET, 2, 12, 12.0, 5.0)
	_hand_label.add_theme_stylebox_override("normal", hand_back)
	_hud.add_child(_hand_label)
	_hint_label = _label(18, Color(1, 1, 1, 0.9))
	_hint_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_hint_label.position = Vector2(-600, -40)
	_hint_label.custom_minimum_size = Vector2(1200, 0)
	_fill_controls()
	_hud.add_child(_hint_label)
	_orders_box = VBoxContainer.new()
	_orders_box.position = Vector2(14, HudKit.BELOW_ROUND)
	_orders_box.custom_minimum_size = Vector2(246, 0)
	_orders_box.size = Vector2(246, 0)
	_orders_box.add_theme_constant_override("separation", 6)
	_orders_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_orders_box)
	_feed = VBoxContainer.new()
	_feed.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_feed.position = Vector2(-376, 100)
	_feed.custom_minimum_size = Vector2(360, 0)
	_feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_feed)


func _fill_controls() -> void:
	if _hint_label:
		_hint_label.text = Keybinds.fill(tr("{move} laufen · {interact} nehmen/ablegen · {primary} halten: schneiden · {jump} springen"))


func _update_hud(delta: float) -> void:
	_message_time -= delta
	if _message_time <= 0.0:
		_center_label.text = ""
		if variant == R.Kitchen.TRUCK and _running:
			for event: Array in _truck_events:
				var until := float(event[0]) - clock
				if until > 0.0 and until < R.TRUCK_WARN:
					_center_label.text = event[2]
					break
		elif variant == R.Kitchen.FLOES and _running and R.floe_gap(clock) > 0.2:
			_center_label.text = "Der Spalt ist offen!"
	var left := maxf(0.0, R.ROUND_TIME - clock) if _running or _game_over else R.ROUND_TIME
	_clock_widget.set_time(left)
	var fair := fair_scores()
	var rows: Array = []
	for k in members.size():
		var text := _kitchen_name(k)
		if sizes[k] < biggest:
			text += " ×%s" % Loc.decimal(String.num(R.fair_factor(sizes[k], biggest), 2))
		var color: Color = Teams.team_color(k) if is_team_mode() else NetworkManager.get_player_color(members[k][0]) if not members[k].is_empty() else Color.GRAY
		rows.append({ "id": k, "name": text, "color": color, "value": fair[k], "own": k == _cam_kitchen })
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["value"] > b["value"] or a["value"] == b["value"] and a["id"] < b["id"])
	_board.set_rows(rows)
	_feed.position.y = _board.size.y + 28.0
	var own := _avatars.local_avatar
	var hand: String = held.get(own.player_id, "") if own else ""
	var target_text := ""
	if _target >= 0 and own and kitchen_of.has(own.player_id):
		var lines: Array = _prompt_lines(_target, hand)
		target_text = str(lines[0]).replace("\n", "  ·  ") if lines[1] else _station_text(_target)
	_hand_label.text = (tr("In der Hand: %s") % R.hand_text(hand) if hand != "" else tr("Hände frei")) \
			+ ("   →   " + target_text if target_text != "" else "")
	var hand_back := _hand_label.get_theme_stylebox("normal") as StyleBoxFlat
	if hand_back:
		hand_back.border_color = Look.hand_color(hand) if hand != "" else Color(PartyTheme.VIOLET, 0.6)
	_hand_label.add_theme_color_override("font_color", Look.hand_color(hand) if hand != "" else Color(0.9, 1.0, 0.9))
	if own == null:
		_hand_label.text = Keybinds.fill(tr("{spectate_prev}/{spectate_next}: andere Küche"))
		show_spectating(members[_cam_kitchen][0] if not members[_cam_kitchen].is_empty() else -1)
	_update_orders()
	_update_help(hand if own else "")


# --- Hilfen ------------------------------------------------------------------------------------

func _start_help() -> void:
	var own := _avatars.local_avatar
	var team := ""
	var color := Color.WHITE
	if own and kitchen_of.has(own.player_id):
		var k: int = kitchen_of[own.player_id]
		if is_team_mode():
			team = tr("Du kochst für %s. Heute: %s.") % [tr(Teams.team_name(k)), tr(R.KITCHEN_NAMES[variant])]
			color = Teams.team_color(k)
		else:
			team = tr("Du hast deine eigene Küche. Heute: %s.") % tr(R.KITCHEN_NAMES[variant])
			color = NetworkManager.get_player_color(own.player_id)
	# Höchstens drei Schritte; was gerade passt, zeigen die blauen Rahmen in der Küche
	var steps: Array = [ # loc
		"Zutat aus der Kiste ({interact}), dann aufs Brett ({primary} halten) oder Fleisch auf den Herd.",
		"Alles auf einen Teller ({interact}). Blauer Rahmen = da passt, was du trägst.",
		"Fertiges Gericht zur Ausgabe, bevor die Bestellung links rot wird.",
	] if own else []
	if _practice.is_new_here: # hat eben geprobt; das Ziel kommt nach „Jetzt gilt's!“
		get_tree().create_timer(Practice.GO_TIME).timeout.connect(func() -> void:
			if is_inside_tree() and not _game_over:
				_help.intro(GOAL, team, color))
	else:
		_kitchen_hint_after_card = _help.intro(GOAL, team, color, steps)


## Nächster Schritt passend zur Hand, Warnung vor verbranntem Fleisch, Schild über der Ausgabe.
func _update_help(hand: String) -> void:
	if not _running or _game_over:
		return
	_center_label.visible = not _help.is_card_open()
	if _kitchen_hint_after_card and not _help.is_card_open():
		_kitchen_hint_after_card = false
		_show_message("%s\n%s" % [tr(R.KITCHEN_NAMES[variant]), tr(R.KITCHEN_HINTS[variant])], 5.0)
	var text := _next_step(hand)
	var early: bool = _help.elapsed < HELP_STEP_TIME
	var urgent := hand.ends_with(":v") or R.recipe_of(hand) >= 0
	_help.step(text if early or urgent else "")
	# Fleisch auf dem Herd der eigenen Küche
	var row: Array = items[_cam_kitchen] if _cam_kitchen < items.size() else []
	for s in row.size():
		if stations[s]["type"] != R.Station.STOVE:
			continue
		var item: String = row[s]
		if R.state_of(item) == "b":
			_help.explain_once("fleisch_fertig", tr("Fleisch ist gar! Schnell vom Herd ({interact}), sonst verbrennt es."))
		elif R.state_of(item) == "v":
			_help.explain_once("fleisch_verbrannt", tr("Verbrannt! Verbranntes Fleisch gehört in den Müll."))
	# Gericht fertig: Schild über der Ausgabe (eins für beide Ausgabe-Felder, sie liegen nebeneinander)
	var ready := R.recipe_of(hand) >= 0
	if ready != _serve_marked and _cam_kitchen < _kitchens.size():
		_serve_marked = ready
		var nodes: Array = _kitchens[_cam_kitchen]["stations"]
		for s in stations.size():
			if stations[s]["type"] != R.Station.SERVE:
				continue
			var station: Node3D = (nodes[s] as Node3D).get_parent()
			if ready:
				_help.add_marker(station, "Ausgabe ▼", Color(0.6, 1.0, 0.6), 2.2, false) # loc
			else:
				_help.remove_marker(station)
			break


## Was mit dem, was man trägt, als Nächstes zu tun ist.
func _next_step(hand: String) -> String:
	if hand == "":
		return tr("Hol eine Zutat aus einer Kiste ({interact}) oder einen Teller vom Stapel.")
	if R.is_plate(hand):
		if R.recipe_of(hand) >= 0:
			return tr("%s ist fertig: ab zur Ausgabe ({interact})!") % R.describe(hand)
		if R.plate_parts(hand).is_empty():
			return tr("Leerer Teller: Geh zu einer fertigen Zutat und leg sie drauf ({interact}).")
		return tr("Noch nicht fertig: Leg die fehlenden Zutaten aus der Bestellung drauf.")
	var ingredient := R.ingredient_of(hand)
	match R.state_of(hand):
		"v":
			return tr("Verbrannt! Ab in den Müll ({interact}).")
		"r":
			if R.CHOP.has(ingredient):
				return tr("Aufs Brett legen ({interact}), dann {primary} halten: schneiden.")
			if R.COOK.has(ingredient):
				return tr("Auf den Herd legen ({interact}). Rechtzeitig wieder runter, sonst verbrennt es!")
	return tr("Fertig zum Anrichten: Leg es auf einen Teller ({interact}).")


func _station_text(s: int) -> String:
	var item: String = items[_cam_kitchen][s]
	match stations[s]["type"]:
		R.Station.CRATE:
			return tr("Kiste: %s") % R.ingredient_name(stations[s]["extra"])
		R.Station.PLATES:
			return tr("Teller")
		R.Station.SERVE:
			return tr("Ausgabe")
		R.Station.TRASH:
			return tr("Müll")
		R.Station.BOARD:
			return tr("Brett", "Küche") + (": " + R.describe(item) if item != "" else "")
		R.Station.STOVE:
			return tr("Herd") + (": " + R.describe(item) if item != "" else "")
	return R.describe(item) if item != "" else tr("Ablage")


func _update_orders() -> void:
	var list: Array = orders[_cam_kitchen] if _cam_kitchen < orders.size() else []
	var key := str(list.map(func(o: Array) -> String: return "%d/%.1f" % [o[0], o[1]]))
	if key != _orders_shown:
		_orders_shown = key
		for child in _orders_box.get_children():
			child.free()
		for order: Array in list:
			_orders_box.add_child(_order_card(order[0]))
	for i in mini(list.size(), _orders_box.get_child_count()):
		var card: Control = _orders_box.get_child(i)
		var bar: ProgressBar = card.get_meta("bar")
		var rest := (float(list[i][1]) - clock) / float(list[i][2])
		bar.value = clampf(rest, 0.0, 1.0) * 100.0
		var color := order_color(rest)
		var fill: StyleBoxFlat = bar.get_theme_stylebox("fill")
		fill.bg_color = color
		var style: StyleBoxFlat = card.get_meta("style")
		style.border_color = color
		# Kurz vor dem Verfallen blinkt der Rand
		if rest < 0.15 and fmod(Time.get_ticks_msec() / 1000.0, 0.5) < 0.2:
			style.border_color = Color(1, 1, 1)


## Ampelfarbe einer Bestellung nach verbliebener Geduld (0..1): grün frisch, gelb eilt, rot verfällt.
static func order_color(rest: float) -> Color:
	if rest > 0.5:
		return Color(0.35, 0.88, 0.35)
	if rest > 0.25:
		return Color(1.0, 0.82, 0.2)
	return Color(1.0, 0.28, 0.2)


func _order_card(recipe: int) -> PanelContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.98, 0.95, 0.86, 0.97) # Bestellzettel
	style.set_corner_radius_all(7)
	style.set_content_margin_all(7)
	style.set_border_width_all(4)
	style.border_color = order_color(1.0)
	style.shadow_color = Color(0, 0, 0, 0.35)
	style.shadow_size = 5
	panel.add_theme_stylebox_override("panel", style)
	panel.set_meta("style", style)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(box)
	box.add_child(Bon.new(recipe))
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(230, 7)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.35, 0.85, 0.35)
	fill.set_corner_radius_all(4)
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.2, 0.14, 0.2, 0.35)
	back.set_corner_radius_all(4)
	bar.add_theme_stylebox_override("fill", fill)
	bar.add_theme_stylebox_override("background", back)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(bar)
	panel.set_meta("bar", bar)
	return panel


func _show_message(text: String, seconds: float) -> void:
	if _center_label:
		_center_label.text = text
		_message_time = seconds


func _add_feed(text: String, color: Color) -> void:
	if _feed == null:
		return
	var label := _label(20, color)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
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
