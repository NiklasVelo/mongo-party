extends Minigame
## Mongo-Imbiss: Jeder hat eine Bude auf demselben Markt. 2:15 Minuten lang kommen Kunden und
## wählen eine Bude nach Preis, Ruf und Werbung. Man setzt den Preis, kauft Zutaten nach, macht
## Werbung und schickt Konkurrenten Ratten in die Küche (die vertreiben Kunden und fressen Vorrat,
## bis der Kammerjäger kommt). Wer am Ende am meisten Geld in der Kasse hat, gewinnt.
##
## Netz: Den Markt führt allein der Server (imbiss_rules.gd). Clients schicken nur Klicks
## (_rpc_action) und bekommen alle TICK Sekunden den Stand aller Buden (_rpc_state) und
## Meldungen (_rpc_news). Kunden sind nur Bild: Jeder Rechner lässt für jeden neuen Verkauf einer
## Bude einen Kunden zu ihr laufen.
##
## Mutation „rattenplage“: Ratten kosten nur ein Drittel, und alle PLAGUE_EVERY Sekunden läuft
## von selbst eine in eine zufällige ungeschützte Küche.
##
## Hilfen (minigames/shared/game_help.gd): Startmeldung mit Bude bzw. Team, beim ersten Mal die drei
## Hebel (Preisgrenzen, Vorrat, Werbung/Ratten; mit Rattenplage deren Regeln), die Preisgrenzen in
## den ersten Sekunden und bei zu hohem Preis unten, „+X T“ über der eigenen Bude bei jedem Verkauf,
## Erklärungen bei leerem Vorrat, Ansturm und kurz vor Schluss (Restvorrat zählt nicht).

const Rules := preload("res://minigames/mongo_imbiss/imbiss_rules.gd")
const ImbissHud := preload("res://minigames/mongo_imbiss/imbiss_hud.gd")
const Stand := preload("res://minigames/mongo_imbiss/imbiss_stand.gd")
const CharacterScene := preload("res://core/character/character.tscn")
const SurfaceMaterial := preload("res://core/surface_material.gd")
const CmdLine := preload("res://core/cmdline.gd")
const BotLevel := preload("res://core/bot_level.gd")
const GameHelp := preload("res://minigames/shared/game_help.gd")
const Teams := preload("res://core/teams.gd")
## Preisgrenzen (aus imbiss_rules.gd: Ruf steigt bis FAIR_PRICE, OUTSIDE_PRICE ist „lieber nichts kaufen“)
const PRICE_HINT := "Bis 5 T steigt dein Ruf, ab 6 T sinkt er  ·  über 7 T gehen viele Kunden lieber heim"
const HELP_STEP_TIME := 30.0
const HELP_LAST_SECONDS := 20.0

const Action := ImbissHud.Action

const MARKET_TIME := 135.0
const TICK := 0.25
## Höchstens so viele Klicks pro Sekunde und Spieler.
const ACTIONS_PER_SECOND := 6.0
## Buden stehen auf einem Bogen um den Platz.
const ARC_RADIUS := 9.0
const ARC_CENTER := Vector3(0, 0, 1.5)
const MAX_ARC := 150.0 # Grad, bei 12 Buden
const MAX_CUSTOMERS := 70

@onready var _hud_layer: CanvasLayer = $HUD
@onready var _world: Node3D = $World

var _hud: ImbissHud
var _rules: Rules # führt nur der Server
var _books: Dictionary = {} # Peer-ID -> Spalten wie Rules.Col
var _elapsed := 0.0
var _running := false
var _plague := false
var _stands: Dictionary = {} # Peer-ID -> Stand
var _characters: Dictionary = {} # Peer-ID -> Character
var _customers: Array = [] # [{ "node", "target", "phase", "wait", "home" }]
var _customer_rng := RandomNumberGenerator.new()
var _help: CanvasLayer

# Nur Server
var _tick_timer := 0.0
var _budget: Dictionary = {}
var _actions: Dictionary = {}

# Nur Testbots
var _bot_timer := 1.0
var _bot_price_timer := 6.0
var _bot_last_sold := 0
var _bot_rat_at := 0.0
var _bot_actions := 0


# --- Lebenszyklus ----------------------------------------------------------------------

func setup(p_players: Array[int], p_teams: Array) -> void:
	_plague = has_mutation("rattenplage")
	var team_of := {}
	for i in p_teams.size():
		for id: int in p_teams[i]:
			team_of[id] = i
	# Auf allen Rechnern gleich (Saat der Runde): Gerichte und Startstand. Ändern tut ihn nur der Server.
	_rules = Rules.new(p_players, GameManager.round_seed, team_of, _plague)
	_books = _rules.books()
	for id in p_players:
		_budget[id] = ACTIONS_PER_SECOND
		_actions[id] = 0
	_customer_rng.seed = GameManager.round_seed + 17
	_build_market(p_players)
	_hud = ImbissHud.new()
	_hud_layer.add_child(_hud)
	_hud.action_pressed.connect(_request_action)
	_hud.visible = false # erst nach dem Countdown, sonst liegt es über dem Intro
	_bot_rat_at = randf_range(25.0, 70.0)
	_help = GameHelp.make(self, "mongo_imbiss")
	_help.step_bottom = 240.0 # über der eigenen Bude und der Ratten-Warnung
	_help.intro_center = 0.4
	_refresh()


func start() -> void:
	_running = true
	_hud.visible = true
	if not NetworkManager.is_dedicated_server():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_hud.add_news("Der Markt ist offen! Preis setzen, Zutaten kaufen, Kunden locken.", Color.WHITE)
	if _plague:
		_hud.add_news("Rattenplage: Ratten kosten nur %d T und laufen auch von selbst herum." % Rules.PLAGUE_RAT_COST,
				Color(1, 0.7, 0.5))
	_refresh()
	_start_help()


func on_player_left(id: int) -> void:
	if _rules:
		_rules.remove_player(id)
	_books.erase(id)


func force_finish() -> void:
	finish(make_ranking(_rules.moneys()))


func _process(delta: float) -> void:
	if _hud == null: # vor setup()
		return
	if _running:
		var before := MARKET_TIME - _elapsed
		_elapsed = minf(_elapsed + delta, MARKET_TIME)
		if is_participant():
			Sfx.countdown(before, MARKET_TIME - _elapsed, self)
		_bot_tick(delta)
	_hud.set_time(MARKET_TIME - _elapsed, _running, _rules.is_rush(_elapsed))
	_move_customers(delta)
	if is_server() and _running and GameManager.phase == GameManager.Phase.PLAYING:
		for id: int in _budget:
			_budget[id] = minf(ACTIONS_PER_SECOND, _budget[id] + delta * ACTIONS_PER_SECOND)
		_tick_timer -= delta
		if _tick_timer <= 0.0:
			_tick_timer += TICK
			_server_tick(TICK)


# --- Server ----------------------------------------------------------------------------

func _server_tick(dt: float) -> void:
	var was_rush := _rules.is_rush(_elapsed - dt)
	for event: Dictionary in _rules.step(dt, _elapsed):
		var id: int = event["id"]
		match event["type"]:
			"plague":
				_broadcast_news("Eine wilde Ratte huscht in die Küche von %s!" % get_player_name(id), 2)
			"empty":
				_broadcast_news("%s ist ausverkauft!" % get_player_name(id), 0)
			"rats_gone":
				_broadcast_news("Die Ratten bei %s sind satt und ziehen weiter." % get_player_name(id), 0)
	if _rules.is_rush(_elapsed) and not was_rush:
		_broadcast_news("Mittagsansturm! Alle haben Hunger.", 1)
	var books := _rules.books()
	_apply_state(_elapsed, books)
	rpc_clients(&"_rpc_state", _elapsed, books)
	if _elapsed >= MARKET_TIME:
		_server_end()


func _server_end() -> void:
	_running = false
	var money := _rules.moneys()
	var text := PackedStringArray()
	for id: int in money:
		report_record([id], money[id])
		text.append("%s %d (%d verkauft, %d Klicks)" % [get_player_name(id), roundi(money[id]), _rules.sold[id],
				_actions.get(id, 0)])
	NetworkManager.log_info("Mongo-Imbiss: Endstand " + ", ".join(text))
	_on_game_over(money)
	rpc_clients(&"_rpc_game_over", money)
	finish(make_ranking(money))


@rpc("any_peer", "call_remote", "reliable")
func _rpc_action(kind: int, arg: int) -> void:
	if not is_server():
		return
	var id := get_sender_id()
	if not _running or not _rules.has_player(id) or _budget.get(id, 0.0) < 1.0:
		return
	_budget[id] -= 1.0
	var ok := false
	match kind:
		Action.PRICE:
			ok = _rules.set_price(id, arg)
		Action.STOCK:
			ok = _rules.buy_stock(id)
		Action.AD:
			ok = _rules.advertise(id)
			if ok:
				_broadcast_news("%s macht Werbung für %s." % [get_player_name(id), Rules.dish_name(_rules.dish[id])], 1)
		Action.RATS:
			ok = _rules.send_rats(id, arg)
			if ok:
				_broadcast_news("%s schickt %s Ratten in die Küche!" % [get_player_name(id), get_player_name(arg)], 2)
				NetworkManager.log_info("Mongo-Imbiss: Ratten von %s an %s" % [get_player_name(id), get_player_name(arg)])
		Action.GUARD:
			ok = _rules.call_guard(id)
			if ok:
				_broadcast_news("%s ruft den Kammerjäger. Die Küche ist wieder sauber." % get_player_name(id), 0)
	if ok:
		_actions[id] += 1
		_send_private(id, &"_rpc_done", kind)


## tone: 0 normal, 1 gut (gelb), 2 Ratten (rot)
func _broadcast_news(text: String, tone: int) -> void:
	_on_news(text, tone)
	rpc_clients(&"_rpc_news", text, tone)


## Server -> ein Spieler (im Host-Modus direkt).
func _send_private(id: int, method: StringName, ...args: Array) -> void:
	if id == local_id():
		callv(method, args)
	elif NetworkManager.is_peer_connected(id):
		callv("rpc_id", [id, method] + args)


# --- Clients ---------------------------------------------------------------------------

func _request_action(kind: int, arg: int) -> void:
	if not _running or not is_participant():
		return
	Sfx.play("druck", -14.0, 0.05, self)
	rpc_server(&"_rpc_action", kind, arg)


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_state(elapsed: float, books: Dictionary) -> void:
	_apply_state(elapsed, books)


func _apply_state(elapsed: float, books: Dictionary) -> void:
	if not _running:
		return
	_elapsed = elapsed
	for id: int in books:
		var old: PackedFloat32Array = _books.get(id, PackedFloat32Array())
		var row: PackedFloat32Array = books[id]
		if not old.is_empty() and _stands.has(id):
			var new_sales := int(row[Rules.Col.SOLD]) - int(old[Rules.Col.SOLD])
			for i in mini(new_sales, 4):
				_spawn_customer(id)
			if new_sales > 0 and id == local_id():
				Sfx.play("antwort", -18.0, 0.2, self)
				_help.float_text(_stands[id], "+%d T" % roundi(new_sales * row[Rules.Col.PRICE]), Color(1, 0.9, 0.4), 3.2)
	_books = books
	_refresh()


@rpc("authority", "call_remote", "reliable")
func _rpc_done(kind: int) -> void:
	if CmdLine.has_flag("bot"):
		_bot_actions += 1
		NetworkManager.log_info("Mongo-Imbiss: Aktion %d" % kind)


@rpc("authority", "call_remote", "reliable")
func _rpc_news(text: String, tone: int) -> void:
	_on_news(text, tone)


func _on_news(text: String, tone: int) -> void:
	_hud.add_news(text, [Color.WHITE, Color(1, 0.9, 0.45), Color(1, 0.55, 0.45)][clampi(tone, 0, 2)])
	if tone == 2:
		Sfx.play("zischen", -10.0, 0.1, self)


@rpc("authority", "call_remote", "reliable")
func _rpc_game_over(money: Dictionary) -> void:
	_on_game_over(money)


func _on_game_over(money: Dictionary) -> void:
	_running = false
	_help.clear()
	_elapsed = MARKET_TIME
	Sfx.play("gong", -8.0, 0.0, self)
	var best := -INF
	for id: int in money:
		best = maxf(best, money[id])
	for id: int in _characters:
		var won: bool = money.has(id) and is_equal_approx(money[id], best)
		_characters[id].anim = "cheer" if won else "idle"
	if money.has(local_id()):
		_hud.add_news("Feierabend! In deiner Kasse: %s" % ImbissHud.money(money[local_id()]), Color.WHITE)
	_refresh()


# --- Darstellung -----------------------------------------------------------------------

func _own_row() -> PackedFloat32Array:
	return _books.get(local_id(), PackedFloat32Array()) if is_participant() else PackedFloat32Array()


func _refresh() -> void:
	if _hud == null:
		return
	var me := local_id()
	var mine := _own_row()
	var can_act := _running and is_participant() and not mine.is_empty()
	_hud.set_stand(mine, can_act, _rules.rat_cost())
	var entries: Array = []
	for id in players:
		if not _books.has(id):
			continue
		var row: PackedFloat32Array = _books[id]
		var can_rat := can_act and id != me and not _rules.same_team(me, id) and mine[Rules.Col.COOLDOWN] <= 0.0 \
				and mine[Rules.Col.CASH] >= _rules.rat_cost() and row[Rules.Col.RATS] <= 0.0 and row[Rules.Col.GUARD] <= 0.0
		var label := get_player_name(id)
		if is_team_mode():
			label = "[T%d] %s" % [get_team_of(id) + 1, label]
		entries.append([label, row[Rules.Col.CASH], NetworkManager.get_player_color(id), id == me, id, can_rat,
				row[Rules.Col.RATS] > 0.0])
	entries.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
	_hud.set_ranking(entries)
	for id: int in _stands:
		if _books.has(id):
			var row: PackedFloat32Array = _books[id]
			_stands[id].show_state(int(row[Rules.Col.PRICE]), int(row[Rules.Col.STOCK]), row[Rules.Col.AD],
					row[Rules.Col.RATS])
			if _running and _characters.has(id):
				_characters[id].anim = "crouch" if row[Rules.Col.RATS] > 0.0 else "idle"
	_update_help(mine)


# --- Hilfen ------------------------------------------------------------------------------------

func _start_help() -> void:
	var mine := _own_row()
	if mine.is_empty():
		_help.intro("Jeder führt eine Imbissbude. Wer am Ende am meisten Geld hat, gewinnt.")
		return
	var team := "Deine Bude: %s" % Rules.dish_name(int(mine[Rules.Col.DISH]))
	var color := NetworkManager.get_player_color(local_id())
	if is_team_mode():
		var t := get_team_of(local_id())
		team = "Du spielst für %s (in der Rangliste T%d): Euer Geld zählt zusammen." % [Teams.team_name(t), t + 1]
		color = Teams.team_color(t)
	var third := "Werbung lockt Kunden. Ratten schickst du über die Rangliste rechts zur Konkurrenz, der Kammerjäger vertreibt sie."
	if _plague:
		third = "Rattenplage: Ratten kosten nur %d T und laufen alle %d s von selbst in ungeschützte Küchen. Halte den Kammerjäger bereit!" % [
				int(Rules.PLAGUE_RAT_COST), int(Rules.PLAGUE_EVERY)]
	_help.intro("Verdien mit deiner Imbissbude das meiste Geld!", team, color, [
		"Preis setzen: Bis 5 T steigt dein Ruf, über 7 T gehen viele Kunden lieber heim.",
		"Zutaten nachkaufen, bevor der Vorrat leer ist. Am Ende zählt nur die Kasse, Restvorrat ist nichts wert.",
		third,
	])
	if _stands.has(local_id()):
		_help.add_marker(_stands[local_id()], "Deine Bude ▼", Color(1, 0.95, 0.5), 4.6, false)


## Preisgrenzen unten, Erklärungen, wenn eine Regel zum ersten Mal zählt.
func _update_help(mine: PackedFloat32Array) -> void:
	if _help == null or not _running or mine.is_empty():
		if _help:
			_help.step("")
		return
	var price := int(mine[Rules.Col.PRICE])
	var too_high := float(price) > Rules.OUTSIDE_PRICE - 0.6
	_help.step(PRICE_HINT if _help.elapsed < HELP_STEP_TIME or too_high else "")
	if _help.elapsed > 15.0 and _stands.has(local_id()):
		_help.remove_marker(_stands[local_id()])
	if too_high:
		_help.explain_once("teuer", "%d T ist vielen zu teuer: Sie kaufen lieber gar nichts." % price)
	if int(mine[Rules.Col.STOCK]) <= 0:
		_help.explain_once("leer", "Vorrat leer! Ohne Zutaten verkaufst du nichts, und dein Ruf sinkt. Nachkaufen!")
	if _rules.is_rush(_elapsed):
		_help.explain_once("ansturm", "Mittagsansturm: doppelt so viele Kunden. Genug Vorrat da?")
	if MARKET_TIME - _elapsed < HELP_LAST_SECONDS:
		_help.explain_once("schluss", "Gleich Feierabend: Restvorrat ist dann nichts wert, nur die Kasse zählt!")


## Platz in der Mitte, Buden im Bogen, Häuser dahinter.
func _build_market(ids: Array[int]) -> void:
	var stone := SurfaceMaterial.make(Color(0.58, 0.55, 0.5), SurfaceMaterial.Kind.STONE)
	var grass := SurfaceMaterial.make(Color(0.35, 0.55, 0.25), SurfaceMaterial.Kind.GRASS)
	_ground(Vector3(80, 0.2, 60), Vector3(0, -0.1, 0), grass)
	var plaza := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = ARC_RADIUS + 3.0
	disc.bottom_radius = ARC_RADIUS + 3.0
	disc.height = 0.06
	disc.radial_segments = 40
	plaza.mesh = disc
	plaza.material_override = stone
	plaza.position = ARC_CENTER + Vector3(0, 0.03, 0)
	_world.add_child(plaza)
	# Häuser hinter den Buden
	var rng := RandomNumberGenerator.new()
	rng.seed = 2133
	var walls := [Color(0.9, 0.82, 0.65), Color(0.85, 0.6, 0.5), Color(0.7, 0.78, 0.85), Color(0.92, 0.9, 0.85)]
	for i in 9:
		var angle := deg_to_rad(-100.0 + i * 25.0)
		var spot := ARC_CENTER + Vector3(sin(angle), 0, -cos(angle)) * (ARC_RADIUS + 7.0)
		var house := Node3D.new()
		house.position = spot
		house.rotation.y = -angle
		_world.add_child(house)
		var h := rng.randf_range(4.0, 6.5)
		var w := rng.randf_range(4.0, 5.5)
		_house_box(house, Vector3(w, h, 4.0), Vector3(0, h / 2.0, 0),
				SurfaceMaterial.make(walls[i % walls.size()], SurfaceMaterial.Kind.PLASTER))
		var roof := MeshInstance3D.new()
		var prism := PrismMesh.new()
		prism.size = Vector3(w + 0.4, 2.0, 4.4)
		roof.mesh = prism
		roof.material_override = SurfaceMaterial.make(Color(0.6, 0.25, 0.2), SurfaceMaterial.Kind.STONE)
		roof.position = Vector3(0, h + 1.0, 0)
		house.add_child(roof)
	# Buden
	var count := ids.size()
	var span := deg_to_rad(minf(MAX_ARC, 25.0 * (count - 1)))
	for i in count:
		var id: int = ids[i]
		var angle := 0.0 if count == 1 else -span / 2.0 + span * i / (count - 1.0)
		var stand: Stand = Stand.new()
		stand.position = ARC_CENTER + Vector3(sin(angle), 0, -cos(angle)) * ARC_RADIUS
		stand.rotation.y = -angle
		_world.add_child(stand)
		stand.build(NetworkManager.get_player_color(id), Rules.dish_name(int(_books[id][Rules.Col.DISH])))
		_stands[id] = stand
		var character: Character = CharacterScene.instantiate()
		stand.add_child(character)
		character.setup_for_player(id)
		character.position = Vector3(0, 0, -0.35)
		_characters[id] = character


func _ground(size: Vector3, pos: Vector3, material: Material) -> void:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = material
	mesh.position = pos
	_world.add_child(mesh)


func _house_box(parent: Node3D, size: Vector3, pos: Vector3, material: Material) -> void:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = material
	mesh.position = pos
	parent.add_child(mesh)


# --- Kunden (nur Bild) -----------------------------------------------------------------

func _spawn_customer(id: int) -> void:
	if NetworkManager.is_dedicated_server() or _customers.size() >= MAX_CUSTOMERS:
		return
	var body := Node3D.new()
	var color := Color.from_hsv(_customer_rng.randf(), 0.45, 0.85)
	var torso := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.22
	capsule.height = 0.9
	capsule.radial_segments = 8
	capsule.rings = 2
	torso.mesh = capsule
	torso.material_override = Stand._flat(color)
	torso.position.y = 0.45
	body.add_child(torso)
	var head := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.3, 0.3, 0.3)
	head.mesh = box
	head.material_override = Stand._flat(Color(0.98, 0.85, 0.7))
	head.position.y = 1.05
	body.add_child(head)
	var home := Vector3(_customer_rng.randf_range(-10.0, 10.0), 0, 14.0)
	body.position = home
	_world.add_child(body)
	_customers.append({ "node": body, "target": _stands[id].customer_spot(), "phase": 0, "wait": 0.7,
			"home": home, "stand": id })


func _move_customers(delta: float) -> void:
	for customer: Dictionary in _customers.duplicate():
		var node: Node3D = customer["node"]
		if not is_instance_valid(node):
			_customers.erase(customer)
			continue
		var goal: Vector3 = customer["target"] if customer["phase"] == 0 else customer["home"]
		if customer["phase"] == 1:
			customer["wait"] -= delta
			if customer["wait"] <= 0.0:
				customer["phase"] = 2
			continue
		var to := goal - node.position
		to.y = 0.0
		var step := 7.0 * delta
		if to.length() <= step:
			node.position = goal
			if customer["phase"] == 0:
				customer["phase"] = 1
				if _stands.has(customer["stand"]):
					_stands[customer["stand"]].pop()
			else:
				node.queue_free()
				_customers.erase(customer)
			continue
		node.position += to.normalized() * step
		node.rotation.y = atan2(to.x, to.z)
		node.position.y = absf(sin(_elapsed * 14.0 + node.position.x)) * 0.08 # wippen beim Gehen


# --- Testbots (--bot) ------------------------------------------------------------------

func _bot_tick(delta: float) -> void:
	if not CmdLine.has_flag("bot") or not is_participant() or not _books.has(local_id()):
		return
	_bot_timer -= delta
	_bot_price_timer -= delta
	if _bot_timer > 0.0:
		return
	_bot_timer = BotLevel.reaction(randf_range(0.6, 1.4))
	var row := _own_row()
	var cash := row[Rules.Col.CASH]
	var stock := int(row[Rules.Col.STOCK])
	var price := int(row[Rules.Col.PRICE])
	# Ratten in der eigenen Küche: Kammerjäger
	if row[Rules.Col.RATS] > 0.0 and cash >= Rules.GUARD_COST and BotLevel.hits(0.8):
		_request_action(Action.GUARD, 0)
		return
	# Vorrat knapp: nachkaufen (am Ende nicht mehr zu viel)
	var left := MARKET_TIME - _elapsed
	if stock < 6 and cash >= Rules.PACK_COST and left > stock * 2.0 + 6.0 and BotLevel.hits(0.9):
		_request_action(Action.STOCK, 0)
		return
	# Preis anpassen: läuft es gut, teurer, sonst billiger
	if _bot_price_timer <= 0.0:
		_bot_price_timer = randf_range(5.0, 8.0)
		var sold := int(row[Rules.Col.SOLD])
		var rate := (sold - _bot_last_sold) / 6.0
		_bot_last_sold = sold
		# gerechter Anteil an allen Kunden, gemessen ohne Werbung und Ratten
		var fair := _rules.customers_per_second(_elapsed) / maxf(1.0, _books.size())
		var target := price
		if row[Rules.Col.AD] <= 0.0 and row[Rules.Col.RATS] <= 0.0:
			if rate > fair * 1.1 and price < 9:
				target = price + 1
			elif rate < fair * 0.6 and price > 3:
				target = price - 1
		if target != price:
			_request_action(Action.PRICE, target)
			return
	# Werbung im Ansturm oder wenn genug Geld da ist
	if row[Rules.Col.AD] <= 0.0 and cash >= Rules.AD_COST + Rules.PACK_COST and stock >= 10 \
			and (_rules.is_rush(_elapsed) or cash > 150.0) and left > 15.0 and BotLevel.hits(0.5):
		_request_action(Action.AD, 0)
		return
	# Ratten an den, der vorn liegt (wenn er mehr hat als man selbst)
	if _elapsed > _bot_rat_at and row[Rules.Col.COOLDOWN] <= 0.0 and cash >= _rules.rat_cost() + Rules.PACK_COST:
		var target := _bot_rat_target()
		if target != 0 and _books[target][Rules.Col.CASH] > cash:
			_bot_rat_at = _elapsed + randf_range(25.0, 50.0)
			_request_action(Action.RATS, target)


func _bot_rat_target() -> int:
	var best := 0
	var most := -INF
	for id: int in _books:
		var row: PackedFloat32Array = _books[id]
		if id == local_id() or _rules.same_team(local_id(), id) or row[Rules.Col.RATS] > 0.0 or row[Rules.Col.GUARD] > 0.0:
			continue
		if row[Rules.Col.CASH] > most:
			most = row[Rules.Col.CASH]
			best = id
	return best
