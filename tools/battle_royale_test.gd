extends Node
## Tests vom Battle Royale ohne Fenster (als Szene, weil das Spiel die Autoloads braucht):
##   godot --headless --path . res://tools/battle_royale_test.tscn
## Endet mit 0 (alles gut) oder 1. Der Weg über das echte Netz: tools/battle_royale_lauf.sh

const CmdLine := preload("res://core/cmdline.gd")
const MinigameRegistry := preload("res://core/minigame_registry.gd")
const Teams := preload("res://core/teams.gd")
const Rules := preload("res://minigames/battle_royale/br_rules.gd")
const BrFighter := preload("res://minigames/battle_royale/br_fighter.gd")
const BrIcons := preload("res://minigames/battle_royale/br_icons.gd")
const BrLoot := preload("res://minigames/battle_royale/br_loot.gd")
const BrMap := preload("res://minigames/battle_royale/br_map.gd")
const Sicht := preload("res://tools/battle_royale_sicht.gd")
const ROLLS := 20000

var _failed := 0
var _checks := 0
var _done: Array = []
var _rng := RandomNumberGenerator.new()
var _game: Node
var _combat: Node
var _loot: Node
var _avatars: Node
var _revive: Node
## Freie, ebene Stelle (zugefrorener See)
var _spot := Vector3.ZERO


func _ready() -> void:
	_rng.seed = 42
	_test_rolls()
	_test_damage()
	_test_fighter()
	_test_swap()
	_test_icons()
	_test_knife_rules()
	_test_team_sizes()
	await _test_game()
	await _test_team_game()
	# Ein Skriptfehler bricht nur die eine Funktion ab, das darf nicht als bestanden gelten
	_check(_done == ["solo", "team"], "nicht bis zum Ende gekommen: %s" % [_done])
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


func _near(a: float, b: float, tolerance := 0.01) -> bool:
	return absf(a - b) <= tolerance


# --- Stufen und Waffen würfeln --------------------------------------------------------------

func _test_rolls() -> void:
	var allowed := {
		"pistol": [0, 1, 2], "smg": [0, 1, 2, 3, 4], "rifle": [0, 1, 2, 3, 4], "shotgun": [0, 1, 2, 3, 4],
		"sniper": [3, 4], "rocket": [4],
	}
	var kinds := {}
	var rarities := {}
	for i in ROLLS * 2:
		var item := Rules.roll_weapon(_rng)
		kinds[item["kind"]] = int(kinds.get(item["kind"], 0)) + 1
		var key := [item["kind"], item["rarity"]]
		rarities[key] = int(rarities.get(key, 0)) + 1
	_check(kinds.size() == 6, "nicht sechs Waffen: %s" % [kinds.keys()])
	for kind: String in Rules.WEAPONS:
		var share: float = 100.0 * kinds[kind] / (ROLLS * 2)
		_check(_near(share, Rules.WEAPONS[kind]["chance"], 1.0), "%s: %.1f %% statt %.1f" % [kind, share, Rules.WEAPONS[kind]["chance"]])
		var weights := Rules.rarity_weights(kind)
		var total := 0.0
		for w: float in weights:
			total += w
		_check(_near(total, 100.0), kind + ": Stufen ergeben nicht 100 %")
		for r in 5:
			var part: float = 100.0 * rarities.get([kind, r], 0) / kinds[kind]
			_check(allowed[kind].has(r) == (part > 0.0), "%s gibt es in Stufe %d: %.1f %%" % [kind, r, part])
			_check(_near(part, weights[r], 3.0), "%s Stufe %d: %.1f %% statt %.1f" % [kind, r, part, weights[r]])
	# Joshs Häufigkeiten (die Sniper auf Niklas' Wunsch seltener) und die Stufen im Wortlaut
	_check(Rules.WEAPONS.keys().map(func(k: String) -> float: return Rules.WEAPONS[k]["chance"]) == [25.0, 23.0, 23.0, 23.0, 4.0, 2.0], "Häufigkeit der Waffen")
	_check(Rules.RARITY_WEIGHTS == [35.0, 30.0, 20.0, 11.0, 4.0], "Häufigkeit der Stufen")
	var items := {}
	for i in ROLLS:
		var item := Rules.roll_item(_rng)
		items[item["kind"]] = true
		_check(item["count"] <= Rules.ITEMS[item["kind"]]["stack"], "Fundstelle mit zu vielen " + item["kind"])
	_check(items.size() == 4, "nicht vier Gegenstände")
	# Niklas' Wunsch: Schild öfter (häufigster Gegenstand, gut ein Drittel), Raketenwerfer seltener (immer Gold)
	var item_chance := func(k: String) -> float: return Rules.ITEMS[k]["chance"]
	_check(Rules.ITEMS.keys().all(func(k: String) -> bool: return k == "shield" or item_chance.call(k) < item_chance.call("shield")), "Schild nicht der häufigste Gegenstand")
	_check(item_chance.call("shield") >= 35.0 and absf(Rules.ITEMS.values().reduce(func(a: float, v: Dictionary) -> float: return a + v["chance"], 0.0) - 100.0) < 0.01, "Schild-Anteil / Summe der Gegenstände")
	_check(Rules.WEAPONS["rocket"]["chance"] <= 2.0 and Rules.WEAPONS["rocket"]["rarity"] == [0, 0, 0, 0, 100], "Raketenwerfer zu häufig oder nicht immer Gold")
	var shield_share := 0.0
	for i in ROLLS:
		shield_share += float(Rules.roll_item(_rng)["kind"] == "shield")
	_check(_near(100.0 * shield_share / ROLLS, 40.0, 2.0), "Schild gewürfelt in %.1f %%" % (100.0 * shield_share / ROLLS))
	for i in 200:
		var chest := Rules.roll_chest(_rng)
		_check(chest.size() == 2 and Rules.is_weapon(chest[0]) and not Rules.is_weapon(chest[1]), "Kiste: %s" % [chest])
	# Lootdrops: zwei oder drei, immer lila oder goldene Waffe und Heilung oder Schild
	var counts := {}
	var snipers := 0
	for i in 1000:
		var drop := Rules.roll_drop(_rng)
		_check(drop.size() == 2 and Rules.is_weapon(drop[0]) and drop[0]["rarity"] >= Rules.Rarity.PURPLE and drop[0]["kind"] != "pistol"
				and drop[1]["kind"] in ["medkit", "bandage", "shield"], "Lootdrop: %s" % [drop])
		_check(drop[0]["kind"] != "rocket" or drop[0]["rarity"] == Rules.Rarity.GOLD, "lila Raketenwerfer")
		var times := Rules.roll_drop_times(_rng)
		counts[times.size()] = true
		snipers += int(drop[0]["kind"] == "sniper")
	_check(snipers > 20 and snipers < 90, "Sniper in %d von 1000 Lootdrops" % snipers)
	_check(counts.size() == 2 and counts.has(2) and counts.has(3), "Lootdrops je Runde: %s" % [counts.keys()])
	# Netzformat
	var list := [Rules.make_item("rocket", 4), {}, Rules.make_item("grenade", -1, 3)]
	_check(Rules.unpack(Rules.pack(list)) == list, "Gegenstände gehen im Netz kaputt")
	_check(Rules.unpack(PackedInt32Array([99, 0, 0, 0, 0])) == [{}], "unbekannte Art aus dem Netz")


func _test_damage() -> void:
	var josh := { # Schaden, Kugeln, Magazin, Pause, Nachladen
		"pistol": [25, 1, 12, 0.25, 1.2], "smg": [12, 1, 30, 0.08, 1.8], "rifle": [22, 1, 30, 0.15, 2.2],
		"shotgun": [11, 8, 5, 0.9, 3.0], "sniper": [110, 1, 5, 2.2, 2.5], "rocket": [100, 1, 1, 0.5, 3.0],
	}
	for kind: String in josh:
		var w: Dictionary = Rules.WEAPONS[kind]
		var j: Array = josh[kind]
		_check(_near(Rules.damage(kind, Rules.Rarity.BLUE), j[0]) and w["pellets"] == j[1] and w["mag"] == j[2]
				and (kind == "rocket" or w["cooldown"] == j[3]) and w["reload"] == j[4], kind + ": Blau ist nicht Joshs Wert")
		var factors := [0.9, 0.95, 1.0, 1.05, 1.1]
		for r in 5:
			_check(_near(Rules.damage(kind, r), j[0] * factors[r]), "%s Stufe %d: Schaden" % [kind, r])
		_check(_near(Rules.damage(kind, 2, true), j[0] * (2.0 if kind == "sniper" else (1.0 if kind == "rocket" else 1.5))), kind + ": Kopftreffer")
	_check(Rules.make_item("rocket", 4)["ammo"] + Rules.make_item("rocket", 4)["reserve"] == 5, "nicht fünf Raketen")
	_check(Rules.blast_factor(0.5) == 1.0 and Rules.blast_factor(5.0) == 0.0 and Rules.blast_factor(3.0) == 0.5, "Explosion")


# --- Inventar, Feuerrate, Nachladen, Heilen -----------------------------------------------------

func _test_fighter() -> void:
	var f := BrFighter.new()
	_check(f.slots.size() == 6 and Rules.is_knife(f.item()) and not f.try_fire(1.0), "Messer schießt")
	f.take_in(Rules.make_item("rifle", 2))
	_check(f.selected == 1 and f.item()["kind"] == "rifle", "aus der Messerhand nicht zugegriffen")
	# Dauerfeuer, viel schneller angefragt als erlaubt
	var shots := 0
	var t := 10.0
	while t < 13.0:
		shots += int(f.try_fire(t))
		t += 0.01
	_check(shots <= 22 and shots >= 19, "Sturmgewehr schießt %d mal in 3 s" % shots)
	while f.item()["ammo"] > 0:
		f.try_fire(t)
		t += 0.15
	_check(f.reload_end > t and not f.try_fire(t + 1.0), "schießt beim Nachladen")
	f.tick(f.reload_end)
	_check(f.item()["ammo"] == 30 and f.try_fire(t + 5.0), "Nachladen")
	f.start_reload(t + 5.0)
	f.select(3)
	f.tick(t + 20.0)
	f.select(1)
	_check(f.item()["ammo"] == 29, "Platzwechsel bricht Nachladen nicht ab")
	_check(not f.select(6) and not f.select(-1) and f.selected == 1, "Platz 7 gewählt")
	# Raketen gehen aus
	var r := BrFighter.new()
	r.take_in(Rules.make_item("rocket", 4))
	var rockets := 0
	for i in 400:
		rockets += int(r.try_fire(i * 0.1))
		r.tick(i * 0.1)
	_check(rockets == 5, "%d Raketen statt 5" % rockets)
	# Nicht durch Waffentausch schneller schießen
	var q := BrFighter.new()
	q.take_in(Rules.make_item("sniper", 4))
	q.take_in(Rules.make_item("sniper", 4))
	_check(q.try_fire(1.0) and q.select(2) and not q.try_fire(1.2), "Waffentausch umgeht die Feuerrate")
	# Die Sniper feuert in beiden Stufen gleich langsam (TIME_GRACE gleicht nur Netzruckler aus)
	for rarity: int in [3, 4]:
		var s := BrFighter.new()
		s.take_in(Rules.make_item("sniper", rarity))
		_check(s.try_fire(1.0) and not s.try_fire(3.0) and s.try_fire(3.2), "Pause der Sniper, Stufe %d" % rarity)
	_check(Rules.damage("sniper", 4) > Rules.damage("sniper", 3), "goldene Sniper nicht besser als lila")
	# Stapel, voller Rucksack, Tausch
	var g := BrFighter.new()
	_check(g.take_in(Rules.make_item("grenade", -1, 2)).is_empty() and g.take_in(Rules.make_item("grenade", -1, 2)).is_empty()
			and g.slots[1]["count"] == 3 and g.slots[2]["count"] == 1, "Granaten stapeln: %s" % [g.slots])
	for kind: String in ["pistol", "smg", "shotgun"]:
		g.take_in(Rules.make_item(kind, 0))
	_check(not g.slots.has({}), "Plätze: %s" % [g.slots])
	_check(g.take_in(Rules.make_item("grenade", -1, 3)).get("count") == 1 and g.slots[2]["count"] == 3, "Rest bleibt liegen")
	_check(g.take_in(Rules.make_item("grenade", -1, 1)).get("count") == 1 and g.slots[1]["count"] == 3, "voller Stapel getauscht")
	g.select(0)
	_check(g.take_in(Rules.make_item("rifle", 4)).get("kind") == "rifle" and Rules.is_knife(g.item()), "Messer getauscht")
	_check(g.drop_selected().is_empty() and Rules.is_knife(g.item()), "Messer abgelegt")
	g.select(3)
	_check(g.take_in(Rules.make_item("rifle", 4)).get("kind") == "pistol" and g.item()["kind"] == "rifle", "Tausch mit dem gewählten Platz")
	_check(g.drop_selected()["kind"] == "rifle" and g.item().is_empty() and g.drop_all().size() == 4
			and Rules.is_knife(g.slots[0]), "Ablegen (Messer bleibt)")
	# Heilung und Schild
	var h := BrFighter.new()
	h.take_in(Rules.make_item("bandage", -1, 2))
	_check(not h.start_use(0.0, 100.0, 0.0), "Verband bei vollem Leben")
	_check(h.start_use(0.0, 50.0, 0.0) and h.tick(1.9) == "" and not h.start_use(1.0, 50.0, 0.0), "Verband zu früh fertig")
	_check(h.tick(2.0) == "bandage" and h.slots[1]["count"] == 1 and h.tick(9.0) == "", "Verband")
	h.start_use(10.0, 50.0, 0.0)
	h.select(2)
	_check(h.tick(20.0) == "" and h.slots[1]["count"] == 1, "Platzwechsel bricht Heilen nicht ab")
	_check(BrFighter.apply_use("bandage", 50.0, 0.0) == [80.0, 0.0] and BrFighter.apply_use("bandage", 90.0, 5.0) == [100.0, 5.0]
			and BrFighter.apply_use("medkit", 1.0, 7.0) == [100.0, 7.0] and BrFighter.apply_use("shield", 40.0, 30.0) == [40.0, 80.0]
			and BrFighter.apply_use("shield", 40.0, 70.0) == [40.0, 100.0], "Wirkung von Heilung und Schild")
	_check(Rules.ITEMS["bandage"]["use"] == 2.0 and Rules.ITEMS["medkit"]["use"] == 5.0 and Rules.ITEMS["shield"]["use"] == 3.0
			and Rules.ITEMS["grenade"]["stack"] == 3 and Rules.ITEMS["bandage"]["stack"] == 3 and Rules.ITEMS["medkit"]["stack"] == 1
			and Rules.ITEMS["shield"]["stack"] == 2, "Joshs Werte der Gegenstände")


## Umsortieren: was man hält, bleibt in der Hand, mit Munition, Nachladen und Benutzen.
func _test_swap() -> void:
	var f := BrFighter.new()
	_check(not f.swap(1, 2), "zwei leere Plätze getauscht")
	_check(not f.swap(0, 2) and Rules.is_knife(f.slots[0]), "Messer verschoben")
	f.take_in(Rules.make_item("rifle", 2))
	f.take_in(Rules.make_item("sniper", 4))
	f.take_in(Rules.make_item("bandage", -1, 2))
	var before := f.slots.duplicate(true)
	f.dirty = false
	for bad: Array in [[1, 1], [-1, 1], [1, -1], [1, 6], [6, 1], [99, -99], [4, 5], [0, 1], [1, 0], [0, 4]]:
		_check(not f.swap(bad[0], bad[1]), "Tausch %s geht" % [bad])
	_check(f.slots == before and f.selected == 1 and not f.dirty, "ungültiger Tausch ändert etwas: %s" % [f.slots])
	# Nachladen läuft weiter und trifft die richtige Waffe
	f.try_fire(1.0)
	f.start_reload(1.5)
	_check(f.swap(1, 4) and f.selected == 4 and f.item()["kind"] == "rifle" and f.item()["ammo"] == 29 and f.slots[1].is_empty()
			and f.reload_end > 0.0 and f.dirty, "gehaltene Waffe auf einen leeren Platz")
	_check(not f.try_fire(2.0), "Tausch bricht Nachladen ab")
	_check(f.swap(2, 4) and f.selected == 2 and f.slots[4]["kind"] == "sniper" and f.slots[4]["ammo"] == 5, "Tausch mit einem vollen Platz")
	f.tick(1.5 + 2.2)
	_check(f.slots[2]["kind"] == "rifle" and f.slots[2]["ammo"] == 30 and f.slots[4]["ammo"] == 5, "Nachladen nach dem Tausch: %s" % [f.slots])
	# Feuerrate: der Tausch umgeht sie nicht
	f.select(4)
	_check(f.try_fire(10.0) and f.swap(4, 1) and f.selected == 1 and not f.try_fire(10.5) and f.item()["ammo"] == 4, "Tausch umgeht die Feuerrate")
	# Andere Plätze: die Hand bleibt, wo sie ist
	_check(f.swap(2, 3) and f.selected == 1 and f.slots[2]["kind"] == "bandage" and f.slots[2]["count"] == 2, "fremde Plätze tauschen")
	# Benutzen läuft weiter und verbraucht den richtigen Stapel
	f.select(2)
	f.start_use(20.0, 50.0, 0.0)
	_check(f.swap(2, 5) and f.is_using() and f.tick(22.0) == "bandage" and f.slots[5]["count"] == 1, "Benutzen nach dem Tausch")
	# Ablegen trifft, was man hält
	_check(f.swap(3, 5) and f.selected == 3 and f.drop_selected()["kind"] == "bandage" and f.slots[5]["kind"] == "rifle", "Ablegen nach dem Tausch")
	# Leere Hand bleibt stehen und bekommt den Gegenstand, von beiden Seiten
	_check(f.item().is_empty() and f.swap(5, 3) and f.selected == 3 and f.item()["kind"] == "rifle", "in die leere Hand gezogen")
	f.drop_selected()
	_check(f.swap(3, 1) and f.selected == 3 and f.item()["kind"] == "sniper", "leere Hand als erster Platz")
	_check(f.drop_all().size() == 1, "beim Tauschen ging etwas verloren")


## Das Messer: nie Beute, immer grau.
func _test_knife_rules() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 3000:
		var rolled: Array = Rules.roll_chest(rng) + Rules.roll_drop(rng) + [Rules.roll_ground(rng)]
		for item: Dictionary in rolled:
			_check(not Rules.is_knife(item), "Messer als Beute")
	var knife := Rules.make_item("knife")
	_check(knife["rarity"] == Rules.Rarity.GRAY and Rules.label(knife) == "Messer (Grau)" and Rules.knife_damage() == 20.0
			and Rules.unpack(Rules.pack([knife])) == [knife], "Messer: %s" % [knife])


## Jeder Gegenstand hat ein Modell, aus dem das Vorschaubild entsteht (gezeichnet wird nur mit Grafik).
func _test_icons() -> void:
	var keys := BrIcons.all_keys()
	_check(keys.size() == Rules.WEAPONS.size() * 5 + Rules.ITEMS.size() + 1, "%d Vorschaubilder" % keys.size())
	var maker := BrIcons.new()
	for key: Array in keys:
		var model := maker._make_model(key[0], key[1], 1.6)
		var box := AABB()
		for part: MeshInstance3D in model.get_children():
			var own: AABB = model.transform * part.transform * part.mesh.get_aabb()
			box = own if box.size == Vector3.ZERO else box.merge(own)
		_check(box.size.x > 0.3 and box.size.y > 0.3 and box.get_center().length() < 2.0, "Vorschaubild %s: %s" % [key, box])
		model.free()
	maker.free()
	_check(BrIcons.icon({}) == null, "Bild für nichts")


# --- Echte Runde: Spieler 1 ist Host (also auch Kamera und Anzeige), 2 bis 4 sind Gegner ----------

func _test_game() -> void:
	var main := Node.new()
	main.name = "Main"
	var world := Node3D.new()
	world.name = "World"
	main.add_child(world)
	get_tree().root.add_child.call_deferred(main)
	await get_tree().process_frame
	GameManager.set_process(false)
	CmdLine.get_args()["minigame"] = "battle_royale"
	await _start([1, 2, 3, 4], [])

	await _test_spots(_game.get("_map"))
	_test_sight(_game.get("_map"))
	_test_house_walls(_game.get("_map"))
	await _test_stairs(_game.get("_map"))
	_test_not_landed()
	await _test_air_protection()
	for id in [1, 2, 3, 4]:
		_game._phase[id] = _game.Phase.GROUND
	await _test_loot()
	await _test_drops()
	await _test_shots()
	await _test_explosions()
	await _test_vitals()
	await _test_server_swap()
	await _test_out()
	await _test_local()
	await _test_throw_preview()
	await _test_inventory()
	await _test_knife()
	_stop()
	_done.append("solo")


## Neue Runde mit diesen Spielern und Teams ([] = solo), Uhr und Schritte macht der Test.
func _start(ids: Array, teams: Array) -> void:
	var script: Variant = load("res://minigames/battle_royale/battle_royale.gd")
	script.big_from = 5 # die Stellen hier gehören zur kleinen Insel, auch mit 4 Spielern
	NetworkManager.mode = NetworkManager.Mode.HOST
	NetworkManager.players.clear()
	for id: int in ids:
		NetworkManager.players[id] = { "name": "S%d" % id, "color": id, "ready": true, "order": id, "cosmetics": {} }
	CmdLine.get_args()["mode"] = "solo"
	# Sonst würfelt das Spiel manchmal eine Mutation: Dann kommt erst die Phase „Mutation“ und das Minispiel
	# steht nicht nach einem Bild da (Zufallsfehler „nicht bis zum Ende gekommen“)
	CmdLine.get_args()["mutation"] = "aus"
	GameManager._start_round()
	if not teams.is_empty():
		GameManager._unload_minigame()
		GameManager._loaded_round = 0
		GameManager.teams = teams
		GameManager._set_phase(GameManager.Phase.INTRO)
	await get_tree().process_frame
	# Das Minispiel steht nicht immer schon nach einem Bild (ohne Fenster läuft es mal schneller, mal langsamer)
	for i in 300:
		if is_instance_valid(GameManager.minigame) and GameManager.minigame.has_node("Revive"):
			break
		await get_tree().physics_frame
	_game = GameManager.minigame
	_combat = _game.get_node("Combat")
	_loot = _game.get_node("Loot")
	_avatars = _game.get_node("Avatars")
	_revive = _game.get_node("Revive")
	var map: RefCounted = _game.get("_map")
	_spot = Vector3(26, map.ground_y(26, -104) + 0.02, -104)
	GameManager._set_phase(GameManager.Phase.PLAYING)
	_game.set_process(false)
	_game.set_physics_process(false)
	for id: int in _avatars.avatars:
		_avatars.get_avatar(id).set_physics_process(false)
	_game._clock = 30.0


func _stop() -> void:
	GameManager._on_disconnected("")
	NetworkManager.mode = NetworkManager.Mode.OFFLINE


func _place(id: int, pos: Vector3) -> void:
	_avatars.force_position(id, pos)
	_avatars.get_avatar(id).global_position = pos


## Alle nach _spot: 1 in der Mitte, die anderen weit weg.
func _reset() -> void:
	for id: int in _game._alive:
		_place(id, _spot + Vector3(0, 0, 0) if id == 1 else _spot + Vector3(id * 2.0 - 6.0, 0, 11))
		_game._health[id] = 100.0
		_game._shield[id] = 0.0
		_combat.fighters[id] = BrFighter.new()
	_game._clock += 10.0
	await _frames()


## Drei Physikschritte und dabei auch mindestens zwei Bilder. Nur physics_frame reicht nicht: Nach einem Hänger holt Godot mehrere
## Schritte in einem Bild nach, und wer in _process nachzieht (die Kamera), steht dann noch wie vorher.
func _frames() -> void:
	for i in 3:
		await get_tree().physics_frame
		await get_tree().process_frame


func _give(id: int, kind: String, rarity := -1, count := 1) -> void:
	_combat.fighters[id].take_in(Rules.make_item(kind, rarity, count))


func _chest_at(id: int) -> Vector3:
	return _avatars.position_of(id) + Vector3.UP * 1.0


func _test_spots(map: RefCounted) -> void:
	_check(_loot.chests.size() - _loot._ride_list().size() == 40, "%d Kisten" % _loot.chests.size())
	_check(_loot.items.size() == 60, "%d Fundstellen" % _loot.items.size())
	var spots := BrLoot.make_spots(map)
	var again := BrMap.new()
	var root := Node3D.new()
	again.build(root, false)
	_check(BrLoot.make_spots(again) == spots, "Plätze der Beute sind nicht überall gleich")
	root.free()
	await _frames()
	var space: PhysicsDirectSpaceState3D = _game.get_world_3d().direct_space_state
	for list: Array in [[spots["chests"], 0.72, "Kiste"], [spots["ground"], 0.0, "Fundstelle"]]:
		for pos: Vector3 in list[0]:
			# Boden direkt darunter (neben der Kiste, die selbst fest ist)
			var up: Vector3 = pos + Vector3.UP * 1.4
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(up, pos + Vector3.DOWN * 2.0, 1))
			_check(not hit.is_empty() and _near(hit["position"].y, pos.y + list[1], 0.35), "%s schwebt oder steckt fest: %s" % [list[2], pos])
			# Von mindestens einer Seite kommt man heran
			var free := 0
			for i in 8:
				var side := Vector3.UP * 1.0 + Vector3(cos(i * PI / 4), 0, sin(i * PI / 4)) * 1.3
				free += int(space.intersect_ray(PhysicsRayQueryParameters3D.create(pos + Vector3.UP, pos + side, 1)).is_empty())
			_check(free >= 2, "%s eingemauert: %s" % [list[2], pos])


## Deckung: kaum freie Schussbahnen über 100 m, wenige Fenster, trotzdem kommt man überall hin.
func _test_sight(map: RefCounted) -> void:
	var space: PhysicsDirectSpaceState3D = _game.get_world_3d().direct_space_state
	var sight := Sicht.measure(map, space, Sicht.stand_points(map, space))
	# Vor der zusätzlichen Deckung waren es 9, 11 und 31 %
	for limit: Array in [["alle", 2.0], ["schnee", 2.0], ["berg", 6.0]]:
		var part := Sicht.share(sight[limit[0]], 100)
		_check(part < limit[1], "freie Sicht über 100 m ab %s: %.2f %%" % [limit[0], part])
	_check(map.stats["windows"] <= 70, "%d Fenster" % map.stats["windows"])
	var reach := Sicht.reachable(map, space)
	_check(reach["reached"] > reach["free"] * 0.99, "nur %d von %d Feldern erreichbar" % [reach["reached"], reach["free"]])
	_check(Sicht.unreachable_spots(map, reach).is_empty(), "Beute nicht erreichbar: %s" % [Sicht.unreachable_spots(map, reach)])
	# Jede Deckung hält Schüsse auf (derselbe Strahl wie in _server_shot)
	for spot: Array in BrMap.COVER:
		var at := Vector3(spot[0], map.ground_y(spot[0], spot[1]) + 2.5, spot[1])
		for side: Vector3 in [Vector3(8, 0, 0), Vector3(0, 0, 8)]:
			_check(not _combat._ray(at + side, at - side, 1).is_empty(), "Schuss geht durch die Deckung bei %s" % [spot])


## Zweistöckige Häuser: Neben den Rampen ist die Außenwand auch in Höhe der Decken dicht, und kein Fenster klafft dort.
func _test_house_walls(map: RefCounted) -> void:
	var space: PhysicsDirectSpaceState3D = _game.get_world_3d().direct_space_state
	var houses := 0
	for spot: Array in map.house_spots:
		if spot[3] != 2:
			continue
		houses += 1
		var c: Vector3 = spot[0]
		var ramp_from: float = -spot[2] / 2.0 + BrMap.HOLE_FROM
		for side: float in [-1.0, 1.0]:
			var open: Array = []
			var z := ramp_from + 0.05
			while z < ramp_from + BrMap.HOLE_D:
				for y: float in [2.9, 3.02, 3.1, 3.18, 3.3, 6.1, 6.22, 6.3, 6.38, 6.5]:
					var at := c + Vector3(side * spot[1] / 2.0, y, z)
					var out := Vector3(side * 0.4, 0, 0) # von außen nach innen, nur durch die Wand
					if space.intersect_ray(PhysicsRayQueryParameters3D.create(at + out, at - out, 1)).is_empty():
						open.append(Vector2(z, y))
				z += 0.25
			_check(open.is_empty(), "Haus bei %s, Seite %s: Schlitz an der Treppe %s" % [c, side, open.slice(0, 4)])
			# Vor einer Rampe liegt kein Fenster (Brusthöhe über den Stufen)
			var level := 0 if _has_ramp(space, c, spot, side, 0) else 1
			_check(_has_ramp(space, c, spot, side, level), "keine Rampe bei %s" % c)
			for i in 9:
				var part := 0.05 + i * 0.1
				var y := level * 3.2 + 3.2 * part + 0.6
				var at := c + Vector3(side * spot[1] / 2.0, y, ramp_from + BrMap.HOLE_D * (1.0 - part))
				_check(not space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3(side, 0, 0), at - Vector3(side * 0.4, 0, 0), 1)).is_empty(),
						"Haus bei %s: Loch neben der Rampe, Höhe %.1f" % [c, y])
	_check(houses == 5, "%d zweistöckige Häuser" % houses)


func _has_ramp(space: PhysicsDirectSpaceState3D, c: Vector3, spot: Array, side: float, level: int) -> bool:
	var at := c + Vector3(side * (spot[1] / 2.0 - 1.15), level * 3.2 + 2.5, -spot[2] / 2.0 + BrMap.HOLE_FROM + BrMap.HOLE_D / 2.0)
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at, at + Vector3.DOWN * 2.0, 1))
	return not hit.is_empty() and _near(hit["position"].y, at.y - 0.9, 0.3)


## Eine echte Figur läuft beide Rampen hoch und wieder runter, dicht an der Außenwand entlang (kleines und großes Haus).
func _test_stairs(map: RefCounted) -> void:
	var avatar: PlayerAvatar = _avatars.get_avatar(1)
	var before := [avatar.bot, avatar.bot_brain, avatar.controls_enabled, avatar.speed_factor]
	var dir := [Vector2.ZERO]
	avatar.bot = true
	avatar.bot_brain = func(_pos: Vector3) -> Vector2: return dir[0]
	avatar.controls_enabled = true
	avatar.speed_factor = 1.0
	avatar.set_physics_process(true)
	var houses: Array = map.house_spots.filter(func(s: Array) -> bool: return s[3] == 2)
	for spot: Array in [houses[0], houses[4]]:
		var c: Vector3 = spot[0]
		var space: PhysicsDirectSpaceState3D = _game.get_world_3d().direct_space_state
		var first := 1.0 if _has_ramp(space, c, spot, 1.0, 0) else -1.0
		for level in 2:
			var side := first if level == 0 else -first
			var floor_y := c.y + level * 3.2
			var top_z: float = c.z - spot[2] / 2.0 + 0.7
			var foot_z: float = c.z - spot[2] / 2.0 + BrMap.HOLE_FROM + BrMap.HOLE_D + 0.7
			avatar.teleport(Vector3(c.x + side * (spot[1] / 2.0 - 1.15), floor_y + 0.05, foot_z), 0.0)
			for way: Array in [[-1.0, top_z, floor_y + 3.2, "hoch"], [1.0, foot_z, floor_y, "runter"]]:
				dir[0] = Vector2(side * 0.3, way[0]).normalized() # drückt dabei gegen die Wand
				var frames := 0
				while (avatar.global_position.z - way[1]) * way[0] < 0.0 and frames < 240:
					frames += 1
					await get_tree().physics_frame
				_check(frames < 240 and _near(avatar.global_position.y, way[2], 0.35),
						"Rampe %d bei %s: kommt nicht %s, steht bei %s" % [level, c, way[3], avatar.global_position])
	avatar.set_physics_process(false)
	avatar.bot = before[0]
	avatar.bot_brain = before[1]
	avatar.controls_enabled = before[2]
	avatar.speed_factor = before[3]


## Vom Absprung bis zur Landung schadet einem nichts, danach sofort wieder alles.
func _test_air_protection() -> void:
	await _reset()
	var far := Vector3(5000, 0, 5000) # sicher außerhalb der Zone
	_game._phase[1] = _game.Phase.GROUND
	_game._clock = 200.0
	_check(_game._zone.dps(_game._clock) > 0.0, "Zone macht noch keinen Schaden")
	for phase: int in [_game.Phase.PLANE, _game.Phase.FALL, _game.Phase.CHUTE, _game.Phase.GROUND]:
		var landed: bool = phase == _game.Phase.GROUND
		var name: String = _game.Phase.keys()[phase]
		_game._phase[2] = phase
		_check(_game.targets().has(2) == landed, "%s: Ziel für andere" % name)
		_place(2, _spot + Vector3(0, 0, -6))
		await _frames()
		# Schuss, Messer, Explosion und Zone auf dem echten Weg
		var hits := {
			"Schuss": func() -> void: _combat._server_shot(1, Rules.make_item("sniper", 4), _chest_at(1), Vector3.FORWARD, true),
			"Messer": func() -> void: _combat._server_stab(1, _chest_at(2) + Vector3(0, 0, 1.2), Vector3.FORWARD),
			"Explosion": func() -> void: _combat.explode(_chest_at(2) + Vector3(0.8, 0, 0), 60.0, 1),
			"Zone": func() -> void:
				_place(2, far)
				_game._zone_tick(0.1),
		}
		for kind: String in hits:
			_game._health[2] = 100.0
			hits[kind].call()
			_check((_game._health[2] < 100.0) == landed, "%s: %s ergibt %.1f Leben" % [name, kind, _game._health[2]])
			_game._died.clear()
		if not landed: # Schüsse fliegen durch Geschützte hindurch
			_game._phase[3] = _game.Phase.GROUND
			_place(2, _spot + Vector3(0, 0, -6))
			_place(3, _spot + Vector3(0, 0, -9))
			_game._health[3] = 100.0
			await _frames()
			_combat._server_shot(1, Rules.make_item("sniper", 4), _chest_at(1), Vector3.FORWARD, true)
			_check(_game._health[3] < 100.0, "%s: fängt den Schuss für den dahinter ab" % name)
			_game._died.clear()
			_place(3, _spot + Vector3(0, 0, 11))
	# Bots schießen nicht auf Fliegende (Bot = eigene Figur 1, Gegner 2 frei zu sehen)
	for id in [3, 4]:
		_game._phase[id] = _game.Phase.CHUTE
	_place(2, _spot + Vector3(0, 0, -6))
	await _frames()
	_check(_combat._bot_find_enemy(_spot) == 2, "Bot sieht den Gelandeten nicht")
	_game._phase[2] = _game.Phase.CHUTE
	_check(_combat._bot_find_enemy(_spot) == 0, "Bot zielt auf einen am Fallschirm")
	# Der Server stellt die Landung fest: auf dem Boden, auf einer Kante neben der Mitte, spätestens nach MAX_AIR_TIME
	_game._air_time[2] = 10.0
	_place(2, _spot + Vector3(0, 5, -6))
	_game._track_player(2, 0.1)
	_check(_game._phase[2] == _game.Phase.CHUTE and _game.server_damage(2, 10.0, _game.Cause.PLAYER, 1) == 0.0, "5 m über dem Boden ungeschützt")
	_place(2, _spot + Vector3(0, 0.1, -6))
	_game._track_player(2, 0.1)
	_check(_game._phase[2] == _game.Phase.GROUND and _game.server_damage(2, 10.0, _game.Cause.PLAYER, 1) == 10.0, "nach der Landung noch geschützt")
	var spot: Array = _game._map.house_spots.filter(func(s: Array) -> bool: return s[3] == 2)[0]
	var edge: Vector3 = spot[0] + Vector3(spot[1] / 2.0 + 0.2, 7.0, 0)
	_game._phase[2] = _game.Phase.CHUTE
	_place(2, edge + Vector3(0.5, 0, 0)) # daneben, noch in der Luft
	_game._track_player(2, 0.1)
	_check(_game._phase[2] == _game.Phase.CHUTE, "neben der Dachkante schon gelandet")
	_place(2, edge)
	_game._track_player(2, 0.1)
	_check(_game._phase[2] == _game.Phase.GROUND, "auf der Dachkante nicht gelandet")
	_game._phase[2] = _game.Phase.CHUTE
	_place(2, _spot + Vector3(0, 20, -6))
	_game._air_time[2] = _game.MAX_AIR_TIME
	_game._track_player(2, 0.1)
	_check(_game._phase[2] == _game.Phase.GROUND and _near(_avatars.position_of(2).y, _spot.y, 0.3), "bleibt endlos geschützt in der Luft")
	_game._shield[2] = 0.0
	_combat._shots.clear()
	_combat._hits.clear()
	_game._clock = 30.0


func _test_not_landed() -> void:
	_give(1, "rifle", 2)
	_check(not _combat.server_primary(1, _spot, false), "schießt im Flugzeug")
	_game._phase[1] = _game.Phase.CHUTE
	_check(not _combat.server_primary(1, _spot, false) and not _combat.server_interact(1, true, 0), "handelt am Fallschirm")
	_check(_combat._projectiles.is_empty() and _combat._shots.is_empty(), "Schuss in der Luft")


# --- Kisten und Aufheben ------------------------------------------------------------------------

func _test_loot() -> void:
	await _reset()
	var chest: Vector3 = _loot.chests[0]["pos"]
	_place(1, _spot)
	_check(not _combat.server_interact(1, true, 0) and not _loot.chests[0]["open"], "Kiste aus der Ferne geöffnet")
	_check(not _combat.server_interact(1, true, 999) and not _combat.server_interact(1, false, 999), "Unbekanntes geöffnet")
	_place(1, chest + Vector3(0, 0, 1.4))
	_place(2, chest + Vector3(0, 0, 1.6))
	await _frames()
	_game._clock += 1.0
	var before: Array = _loot.items.keys()
	_check(_combat.server_interact(1, true, 0) and _loot.chests[0]["open"], "Kiste geht nicht auf")
	var fresh: Array = _loot.items.keys().filter(func(i: int) -> bool: return not before.has(i))
	_check(fresh.size() == 2, "Kiste gibt %d Dinge" % fresh.size())
	for i: int in fresh:
		var at: Vector3 = _loot.items[i]["pos"]
		_check(at.distance_to(chest) < 1.8 and _near(at.y, chest.y, 0.4), "Inhalt liegt falsch: %s" % at)
	_game._clock += 1.0
	_check(not _combat.server_interact(2, true, 0) and _loot.items.size() == before.size() + 2, "Kiste zweimal geöffnet")
	# Aufheben: nur einer bekommt es
	_game._clock += 1.0
	_check(_combat.server_interact(1, false, fresh[0]), "Aufheben")
	_game._clock += 1.0
	_check(not _combat.server_interact(2, false, fresh[0]), "zweimal aufgehoben")
	_check(_combat.fighters[1].slots.filter(func(s: Dictionary) -> bool: return not s.is_empty()).size() == 2
			and _combat.fighters[2].slots.count({}) == 5, "Inventar nach dem Aufheben")
	# Nicht durch die Hauswand: außen an der Nordwand, Kiste innen
	_place(1, chest + Vector3(0, 0, -1.9))
	await _frames()
	_loot.chests[0]["open"] = false
	_game._clock += 1.0
	_check(not _combat.server_interact(1, true, 0), "Kiste durch die Wand geöffnet")
	_check(chest.distance_to(_avatars.position_of(1)) < 2.4 and _loot.nearest(_avatars.position_of(1)).get("id", -1) != 0, "Kiste wird durch die Wand angeboten")
	_loot.chests[0]["open"] = true
	# Anfragen im Dauerfeuer
	_place(1, _loot.items[fresh[1]]["pos"])
	_game._clock += 1.0
	_combat.server_interact(1, true, 0)
	_check(not _combat.server_interact(1, false, fresh[1]), "Anfragen ohne Pause")
	# Ablegen
	var count: int = _loot.items.size()
	_combat.server_drop(1)
	_check(_loot.items.size() == count + 1 and _combat.fighters[1].slots.count({}) == 5, "Ablegen")
	_test_pickup_lock()


## Selbst Abgelegtes hebt man nicht gleich wieder auf; andere dürfen, und anderes geht vor.
func _test_pickup_lock() -> void:
	_place(1, _spot)
	_place(2, _spot + Vector3(0.5, 0, 0))
	_give(1, "rifle", 2)
	var dropped_ids: Array = _loot.items.keys()
	_game._clock += 1.0
	_combat.server_drop(1)
	var mine: int = _loot.items.keys().filter(func(i: int) -> bool: return not dropped_ids.has(i))[0]
	_game._clock += 1.0
	var slots_before: int = _combat.fighters[1].slots.count({})
	_check(not _combat.server_interact(1, false, mine) and _loot.items.has(mine) and _combat.fighters[1].slots.count({}) == slots_before, "hebt das eben Abgelegte gleich wieder auf")
	_check(_loot.is_locked_here(mine) and _loot.nearest(_avatars.position_of(1)).get("id", -1) != mine, "bietet das eben Abgelegte wieder an")
	# Liegt etwas anderes in Reichweite, geht das vor
	_loot.spill([Rules.make_item("pistol", 0)], _spot + Vector3(1.0, 0, 0), 0.0)
	var other: int = _loot.items.keys().max()
	_check(_loot.nearest(_avatars.position_of(1)).get("id", -1) == other, "anderes Item geht nicht vor")
	# Andere Spieler sofort
	_game._clock += 1.0
	_check(_combat.server_interact(2, false, mine), "Anderer darf das Abgelegte nicht gleich aufheben")
	# Nach der Sperre darf der Ablegende wieder
	_combat.server_drop(2)
	var back: int = _loot.items.keys().max()
	_game._clock += 1.0
	_check(not _combat.server_interact(2, false, back), "Sperre fehlt beim zweiten Ablegen")
	_game._clock += Rules.PICKUP_LOCK
	_check(_combat.server_interact(2, false, back), "Sperre läuft nicht ab")


func _test_drops() -> void:
	await _reset()
	# Nach Plan: in den nächsten Kreis
	_game._zone.generate(_rng, func(p: Vector2) -> bool: return _game._map.ground_y(p.x, p.y) > 0.3)
	_loot._drop_times.assign([70.0, 150.0, 220.0])
	for time: float in [70.0, 150.0, 220.0]:
		_game._clock = time
		var circle: Array = _game._zone.next_circle(time)
		_loot.server_tick()
		_loot.server_tick()
		var number: int = _loot.chests.keys().max()
		var pos: Vector3 = _loot.chests[number]["pos"]
		_check(Vector2(pos.x, pos.z).distance_to(circle[0]) <= circle[1], "Lootdrop außerhalb des nächsten Kreises: %s" % pos)
		_check(_near(_loot.chests[number]["land"], time + 12.0), "Landezeit")
	_check(_loot.chests.size() - _loot._ride_list().size() == 43 and _loot.open_drops().size() == 3, "%d Lootdrops" % (_loot.chests.size() - 40))
	# Erst nach der Landung, aus der Nähe, einmal
	_loot.server_drop([Vector2(_spot.x, _spot.z), 0.0])
	var last: int = _loot.chests.keys().max()
	var at: Vector3 = _loot.chests[last]["pos"]
	_check(at.distance_to(_spot) < 1.0, "Lootdrop fällt nach %s" % at)
	_place(1, at + Vector3(1.5, 0, 0))
	_check(not _combat.server_interact(1, true, last), "Lootdrop in der Luft geöffnet")
	_game._clock += 12.5
	_place(1, at + Vector3(6, 0, 0))
	_check(not _combat.server_interact(1, true, last), "Lootdrop aus der Ferne geöffnet")
	_place(1, at + Vector3(1.5, 0, 0))
	_game._clock += 1.0
	var before: int = _loot.items.size()
	_check(_combat.server_interact(1, true, last) and _loot.items.size() == before + 2, "Lootdrop geht nicht auf")
	_game._clock += 1.0
	_check(not _combat.server_interact(1, true, last), "Lootdrop zweimal geöffnet")
	_loot.update_visuals(0.016, _spot)
	for i: int in _loot.items.keys().slice(-2):
		_loot.server_remove(i)
	for d: int in _loot.chests.keys().filter(_loot.is_drop):
		_loot.chests[d]["open"] = true


# --- Treffer --------------------------------------------------------------------------------------

func _test_shots() -> void:
	await _reset()
	_place(2, _spot + Vector3(0, 0, -8))
	await _frames()
	_give(1, "sniper", 4)
	_check(_combat.server_primary(1, _chest_at(2), true), "Schuss geht nicht")
	_check(_game._died.has(2) and _game._health[2] == 0.0, "Sniper tötet nicht: %s" % _game._health[2])
	_game._died.clear()
	# Stufen wirken auch im Spiel (Rumpftreffer, gezielt, ganz nah)
	for rarity: int in [0, 2, 4]:
		await _reset()
		_place(2, _spot + Vector3(0, 0, -3))
		await _frames()
		_give(1, "rifle", rarity)
		_combat.server_primary(1, _chest_at(2), true)
		_check(_near(_game._health[2], 100.0 - 22.0 * [0.9, 0.0, 1.0, 0.0, 1.1][rarity]), "Sturmgewehr Stufe %d: Leben %s" % [rarity, _game._health[2]])
	# Kopf
	await _reset()
	_place(2, _spot + Vector3(0, 0, -3))
	await _frames()
	_give(1, "pistol", 2)
	_combat.server_primary(1, _chest_at(2) + Vector3.UP * 0.65, true)
	_check(_near(_game._health[2], 62.5), "Kopftreffer: %s" % _game._health[2])
	# Feuerrate, Munition, gefälschte Wünsche
	await _reset()
	_give(1, "pistol", 0)
	_check(_combat.server_primary(1, _spot + Vector3(0, 1, -5), false) and not _combat.server_primary(1, _spot + Vector3(0, 1, -5), false), "Pistole im selben Moment zweimal")
	_combat._rpc_primary(Vector3(NAN, 0, 0), false)
	_check(_combat.fighters[1].item()["ammo"] == 11, "Schuss auf NaN")
	_check(not _combat.server_primary(99, _spot, false), "Fremder schießt")
	# Hinter Deckung passiert nichts
	await _reset()
	var wall := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4, 4, 0.3)
	col.shape = box
	wall.add_child(col)
	_game.add_child(wall)
	wall.global_position = _spot + Vector3(0, 1, -2)
	_place(2, _spot + Vector3(0, 0, -4))
	await _frames()
	_give(1, "sniper", 3)
	_combat.server_primary(1, _chest_at(2), true)
	_check(_game._health[2] == 100.0, "durch die Wand geschossen")
	_combat.explode(_spot + Vector3(0, 0.5, -1.7), 100.0, 1)
	_check(_game._health[2] == 100.0 and _game._health[1] < 100.0, "Explosion geht durch die Wand")
	wall.free()
	_game._died.clear()
	# Auch echte Deckung der Karte hält den Schuss auf
	await _reset()
	var cover := Vector3(18, 0, 82)
	_check(BrMap.COVER.has([18, 82]), "Deckung am Hafenweg fehlt")
	for id: int in [1, 2]:
		var at := cover + Vector3(0, 0, 5 if id == 1 else -5)
		_place(id, Vector3(at.x, _game._map.ground_y(at.x, at.z) + 0.02, at.z))
	await _frames()
	_give(1, "sniper", 4)
	_check(_combat.server_primary(1, _chest_at(2), true) and _game._health[2] == 100.0, "durch die Deckung geschossen")
	var end: Vector3 = _combat._shots[-1][2][0]
	_check(Vector2(end.x - cover.x, end.z - cover.z).length() < 3.5, "Schuss endet bei %s statt an der Deckung" % end)
	# Teams: kein Schaden an Kollegen
	await _reset()
	_game.teams = [[1, 2], [3, 4]]
	_place(2, _spot + Vector3(0, 0, -3))
	await _frames()
	_give(1, "rifle", 4)
	_combat.server_primary(1, _chest_at(2), true)
	_combat.explode(_spot + Vector3(0, 0.5, -3), 80.0, 1)
	_check(_game._health[2] == 100.0 and _game._health[1] < 100.0, "Teamkollege verletzt: %s" % _game._health)
	_game.teams = []
	# Wer am Boden liegt/raus ist, schießt nicht
	_game._phase[1] = _game.Phase.OUT
	_game._clock += 5.0
	_check(not _combat.server_primary(1, _chest_at(3), true), "Ausgeschiedener schießt")
	_game._phase[1] = _game.Phase.GROUND
	_game._died.clear()


func _test_explosions() -> void:
	await _reset()
	_place(2, _spot + Vector3(0, 0, -8))
	_place(3, _spot + Vector3(2.5, 0, -8))
	await _frames()
	_give(1, "rocket", 4)
	_check(_combat.server_primary(1, _chest_at(2), true) and _combat._projectiles.size() == 1, "Rakete fliegt nicht")
	for i in 60:
		_combat.server_tick(1.0 / 60.0)
	_check(_combat._projectiles.is_empty() and _game._health[2] <= 0.0, "Rakete trifft nicht: %s" % _game._health[2])
	_check(_game._health[3] < 100.0 and _game._health[3] > 0.0, "kein Schaden im Umkreis: %s" % _game._health[3])
	_game._died.clear()
	await _reset()
	_give(1, "grenade", -1, 2)
	_check(_combat.server_primary(1, _spot + Vector3(0, 0, -20), false), "Wurf")
	_check(_combat.fighters[1].item()["count"] == 1, "Granate nicht verbraucht")
	var time := 0.0
	var last := Vector3.ZERO
	while not _combat._projectiles.is_empty() and time < 5.0:
		last = _combat._projectiles.values()[0]["pos"]
		_combat.server_tick(1.0 / 60.0)
		time += 1.0 / 60.0
	_check(_near(time, 2.5, 0.05), "Zünder: %s s" % time)
	_check(last.distance_to(_spot) > 5.0 and _near(last.y, _game._map.ground_y(last.x, last.z), 1.5), "Granate landet bei %s" % last)


# --- Leben, Schild, Heilung -----------------------------------------------------------------------

func _test_vitals() -> void:
	await _reset()
	_game._shield[2] = 50.0
	_check(_game.server_damage(2, 30.0, _game.Cause.PLAYER, 1) == 30.0 and _game._shield[2] == 20.0 and _game._health[2] == 100.0, "Schild hält nicht")
	_game.server_damage(2, 30.0, _game.Cause.PLAYER, 1)
	_check(_game._shield[2] == 0.0 and _game._health[2] == 90.0, "Schaden nach dem Schild")
	_game._shield[2] = 50.0
	_game.server_damage(2, 10.0, _game.Cause.ZONE)
	_check(_game._shield[2] == 50.0 and _game._health[2] == 80.0, "Zone geht nicht am Schild vorbei")
	# Über den Server benutzen
	_give(2, "shield", -1, 2)
	_check(_combat.server_primary(2, _spot, false) and _combat.fighters[2].is_using(), "Schildtrank")
	_check(_combat.max_run(2, 8.5) < 8.5, "rennt beim Trinken")
	_game._clock += 2.9
	_combat.server_tick(0.1)
	_check(_game._shield[2] == 50.0, "Schild zu früh")
	_game._clock += 0.2
	_combat.server_tick(0.1)
	_check(_game._shield[2] == 100.0 and _combat.fighters[2].item()["count"] == 1, "Schild: %s" % _game._shield[2])
	_check(not _combat.server_primary(2, _spot, false), "Trank bei vollem Schild")
	_give(2, "medkit")
	_combat.fighters[2].select(2)
	_combat.server_primary(2, _spot, false)
	_game._clock += 5.1
	_combat.server_tick(0.1)
	_check(_game._health[2] == 100.0 and _combat.fighters[2].item().is_empty(), "Verbandskasten")
	_game.server_set_vitals(2, 500.0, 500.0)
	_check(_game._health[2] == 100.0 and _game._shield[2] == 100.0, "mehr als voll")


func _test_out() -> void:
	await _reset()
	_give(4, "rifle", 3)
	_give(4, "bandage", -1, 2)
	var count: int = _loot.items.size()
	_game.server_damage(4, 500.0, _game.Cause.PLAYER, 1)
	_game._flush_deaths()
	_check(not _game._alive.has(4) and _loot.items.size() == count + 2, "Inventar fällt nicht")
	_check(_game.kills_of(1) == 1, "Abschuss zählt nicht")
	_check(not _combat.server_primary(4, _spot, false) and not _combat.fighters.has(4), "Ausgeschiedener handelt")
	_check(_combat._hitboxes[4].collision_layer == 0, "Ausgeschiedener steht im Weg")
	# Mittendrin gegangen
	_give(3, "pistol", 1)
	count = _loot.items.size()
	NetworkManager.players.erase(3)
	_game.on_player_left(3)
	_check(_loot.items.size() == count + 1 and not _combat.fighters.has(3), "Wer geht, lässt nichts fallen")
	await _frames()


# --- Eingabe, Kamera und Anzeige der eigenen Figur ---------------------------------------------------

func _test_local() -> void:
	_place(1, _spot)
	_place(2, _spot + Vector3(0, 0, -8))
	_game._health[2] = 100.0
	_game._shield[2] = 0.0
	_combat.fighters[1] = BrFighter.new()
	_give(1, "rifle", 4)
	_give(1, "sniper", 3)
	_game._own_air = false
	_game._clock += 10.0
	_game._camera.yaw = 0.0
	_game._camera.pitch = 0.0
	_game._process(0.016)
	_game._camera.snap_to_target()
	await _frames()
	_combat.server_tick(0.1)
	_check(_combat.own_slots[1].get("kind") == "rifle" and _combat._hud.active, "Anzeige kennt das Inventar nicht")
	# Lauftempo: gesenkt, und der Server nimmt es mit Spielraum an
	var run: float = PlayerAvatar.SPEED * _avatars.local_avatar.speed_factor
	_check(_near(run, PlayerAvatar.SPEED * Rules.RUN_SPEED) and run < _game.MAX_RUN and run * Rules.USE_SPEED < Rules.USE_MAX_RUN,
			"Lauftempo %s m/s" % run)
	_check(_combat._holders[1].get_child_count() > 0 and _avatars.get_avatar(1).character.holds_item, "Waffe nicht in der Hand")
	for i in 5:
		await get_tree().process_frame
	var aim: Vector3 = _combat._aim_point()
	_check(aim.is_finite() and aim.distance_to(_spot) > 3.0, "Fadenkreuz zeigt auf %s" % aim)
	_check(_combat.primary(_chest_at(2)), "Linksklick schießt nicht")
	_check(_game._health[2] < 100.0, "eigener Schuss trifft nicht")
	_check(not _combat.primary(_chest_at(2)), "zweiter Schuss ohne Pause")
	_check(_avatars.get_avatar(1).character.holds_item and _combat._face_time > 0.0, "Figur dreht sich nicht zum Ziel")
	# Platz 2 per Taste, dann per Server bestätigt
	var key := InputEventKey.new()
	key.physical_keycode = KEY_2
	key.pressed = true
	_combat._unhandled_input(key)
	_check(_combat.own_selected == 2 and _combat.fighters[1].selected == 2, "Taste 2 wählt nicht Platz 3")
	# Messer auf eigener Taste (F), Zifferntasten beginnen bei den Beuteplätzen
	var melee := InputEventKey.new()
	melee.physical_keycode = KEY_F
	melee.pressed = true
	_combat._unhandled_input(melee)
	_check(_combat.own_selected == Rules.KNIFE_SLOT and _combat.fighters[1].selected == Rules.KNIFE_SLOT, "F wählt nicht das Messer")
	key.physical_keycode = KEY_1
	_combat._unhandled_input(key)
	_check(_combat.own_selected == 1, "Taste 1 wählt nicht den ersten Beuteplatz")
	key.physical_keycode = KEY_2
	_combat._unhandled_input(key)
	key.physical_keycode = KEY_G
	_combat._unhandled_input(key)
	_check(_combat.fighters[1].item().is_empty(), "G legt nicht ab")
	_place(1, _spot)
	_game._process(0.016)
	_check(_combat._target.get("text", "") != "Sniper (Lila)", "bietet das eben mit G Abgelegte gleich wieder an: %s" % _combat._target)
	for id: int in _loot._own_locks:
		_loot._own_locks[id] = 0.0 # Sperre abgelaufen
	_game._process(0.016)
	_check(not _combat._target.is_empty() and _combat._target["text"] == "Sniper (Lila)" and _combat._hud.prompt == "E: Sniper (Lila)"
			and _combat._target["color"] == Rules.RARITY_COLORS[3], "Stufe beim Aufheben: %s" % _combat._target)
	_game._clock += Rules.PICKUP_LOCK
	key.physical_keycode = KEY_E
	_combat._unhandled_input(key)
	_check(_combat.fighters[1].item().get("kind") == "sniper", "E hebt nicht auf")
	# Der Server bleibt beim Wort: Anzeige folgt ihm
	_combat.server_tick(0.1)
	_check(_combat.own_slots == _combat.fighters[1].slots, "Anzeige weicht vom Server ab")
	for i in 3:
		_game._process(0.016)
		await get_tree().process_frame


## Die Flugbahn vor dem Wurf ist die des echten Wurfs: im freien Flug und an einer Wand. Halten zeigt sie, Loslassen wirft.
func _test_throw_preview() -> void:
	var own: PlayerAvatar = _avatars.local_avatar
	var before: Array = [_game._camera.yaw, _game._camera.pitch]
	var wall := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(12, 12, 0.3)
	col.shape = box
	wall.add_child(col)
	for case: String in ["frei", "hoch", "Wand"]:
		_place(1, _spot)
		_game._camera.yaw = 0.0
		_game._camera.pitch = 0.9 if case == "hoch" else 0.1
		if case == "Wand":
			_game.add_child(wall)
			wall.global_position = _spot + Vector3(0, 2, -7)
		_combat.fighters[1] = BrFighter.new()
		_give(1, "grenade", -1, 2)
		_game._clock += 5.0
		_combat.server_tick(0.1)
		_game._process(0.016)
		_game._camera.snap_to_target()
		await _frames()
		_combat._fire_wait = 0.0
		# Drücken: Bahn zu sehen, noch kein Wurf
		_combat._trigger = true
		_combat._clicked = true
		_combat._update_throw(own)
		_combat._update_throw(own)
		_check(_combat._preview.visible and _combat._projectiles.is_empty() and _combat.fighters[1].item()["count"] == 2,
				case + ": Halten zeigt keine Bahn oder wirft schon")
		var path: Dictionary = _combat.throw_path(_combat._muzzle(1), _combat._aim_point())
		var points: PackedVector3Array = path["points"]
		# Loslassen: Wurf
		_combat._trigger = false
		_combat._preview.visible = false
		_combat._update_throw(own)
		_check(_combat._projectiles.size() == 1 and _combat.fighters[1].item()["count"] == 1 and not _combat._preview.visible,
				case + ": Loslassen wirft nicht")
		var p: Dictionary = _combat._projectiles.values()[0]
		var off: float = p["pos"].distance_to(points[0])
		var early := false # schon vor dem Ende der Bahn abgeprallt?
		for i in range(1, points.size()):
			var speed: Vector3 = p["vel"]
			_combat.server_tick(1.0 / Engine.physics_ticks_per_second)
			off = maxf(off, p["pos"].distance_to(points[i]))
			early = early or (i < points.size() - 1 and not (p["vel"] - speed).normalized().is_equal_approx(Vector3.DOWN))
		_check(off < 0.001 and not early, "%s: echter Wurf weicht %s m von der Bahn ab (früher Aufprall: %s)" % [case, off, early])
		if case == "Wand":
			_check(path["hit"] and _near(points[-1].z, wall.global_position.z + 0.21, 0.01) and path["normal"].is_equal_approx(Vector3.BACK)
					and p["vel"].z > 0.0, "Bahn endet nicht an der Wand: %s" % points[-1])
		else:
			_check(points[-1].distance_to(_spot) > 5.0, "%s: Bahn endet bei %s" % [case, points[-1]])
		while not _combat._projectiles.is_empty():
			_combat.server_tick(0.05)
	wall.free()
	# Kurzer Druck (Drücken und Loslassen im selben Bild) wirft gleich
	_game._clock += 5.0
	_combat._fire_wait = 0.0
	_combat._clicked = true
	_combat._update_throw(own)
	_check(_combat._projectiles.size() == 1, "kurzer Druck wirft nicht")
	while not _combat._projectiles.is_empty():
		_combat.server_tick(0.05)
	# Platzwechsel bricht ab; Zielen zeigt die Bahn, ohne zu werfen
	_give(1, "grenade", -1, 2)
	_game._clock += 5.0
	_combat.server_tick(0.1)
	_combat._fire_wait = 0.0
	_combat._trigger = true
	_combat._clicked = true
	_combat._update_throw(own)
	_check(_combat._throwing, "Halten nach dem letzten Wurf")
	var slot: int = _combat.own_selected
	_combat._select(Rules.KNIFE_SLOT)
	_combat._trigger = false
	_combat._preview.visible = false
	_combat._update_throw(own)
	_check(not _combat._throwing and _combat._projectiles.is_empty() and not _combat._preview.visible, "Platzwechsel wirft trotzdem")
	_combat._select(slot)
	Input.action_press("aim")
	_combat._update_throw(own)
	Input.action_release("aim")
	_check(_combat._preview.visible and _combat._projectiles.is_empty(), "Zielen zeigt keine Bahn")
	_game._process(0.016) # ohne gefangene Maus: weg damit
	_check(not _combat._preview.visible and _combat._hud.hint != "", "Bahn bleibt stehen oder kein Hinweis")
	_game._health[1] = 100.0
	_game._died.clear()
	_game._camera.yaw = before[0]
	_game._camera.pitch = before[1]
	await _frames()


# --- Umsortieren: Server und Fenster ------------------------------------------------------------------

func _test_server_swap() -> void:
	await _reset()
	_give(2, "rifle", 2)
	_give(2, "sniper", 3)
	var fighter: BrFighter = _combat.fighters[2]
	_check(_combat.server_swap(2, 1, 5) and fighter.slots[5]["kind"] == "rifle" and fighter.selected == 5, "Server tauscht nicht")
	_check(_combat.fighters[3].slots.count({}) == 5, "Tausch trifft andere")
	for bad: Array in [[5, 6], [-1, 5], [5, 5], [1, 3], [0, 5], [5, 0]]:
		_check(not _combat.server_swap(2, bad[0], bad[1]), "Server nimmt Tausch %s an" % [bad])
	_check(not _combat.server_swap(77, 1, 2), "Fremder tauscht")
	# In der Luft, sterbend und nach dem Ausscheiden nicht; die Anzeige wird berichtigt
	_game._phase[2] = _game.Phase.CHUTE
	fighter.dirty = false
	_check(not _combat.server_swap(2, 5, 1) and fighter.slots[5]["kind"] == "rifle" and fighter.dirty, "tauscht am Fallschirm")
	_game._phase[2] = _game.Phase.GROUND
	_game._died[2] = [_game.Cause.ZONE, -1]
	_check(not _combat.server_swap(2, 5, 1), "tauscht sterbend")
	_game._died.clear()
	# Nach dem Tausch schießt und legt man ab, was man hält
	_check(_combat.server_primary(2, _chest_at(3), false) and fighter.slots[5]["ammo"] == 29, "schießt nach dem Tausch nicht")
	var lying: int = _loot.items.size()
	_combat.server_drop(2)
	_check(fighter.slots[5].is_empty() and fighter.slots[2]["kind"] == "sniper" and _loot.items.size() == lying + 1, "Ablegen nach dem Tausch")
	_combat._shots.clear()


func _press(code: Key, pressed := true) -> void:
	var key := InputEventKey.new()
	key.physical_keycode = code
	key.keycode = code
	key.pressed = pressed
	get_viewport().push_input(key)


func _mouse(pos: Vector2, pressed: bool) -> void:
	var move := InputEventMouseMotion.new()
	move.position = pos
	move.global_position = pos
	get_viewport().push_input(move, true)
	var click := InputEventMouseButton.new()
	click.position = pos
	click.global_position = pos
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = pressed
	get_viewport().push_input(click, true)


## Das Fenster mit echten Tasten und Klicks.
func _test_inventory() -> void:
	var window: Control = _combat._inventory
	_place(1, _spot)
	_combat.fighters[1] = BrFighter.new()
	_give(1, "rifle", 4)
	_give(1, "grenade", -1, 2)
	_combat.server_tick(0.1)
	_game._process(0.016)
	_check(not window.is_open(), "Inventar von selbst offen")
	var at := func(slot: int) -> Vector2: return window.slot_rect(slot).get_center()
	var kinds := func() -> Array: return _combat.fighters[1].slots.map(func(i: Dictionary) -> String: return i.get("kind", ""))
	_press(KEY_TAB)
	_check(window.is_open() and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "Tab öffnet das Inventar nicht")
	_press(KEY_TAB, false)
	_check(window.is_open(), "kurzer Druck auf Tab schließt gleich wieder")
	for i in Rules.SLOTS:
		_check(get_viewport().get_visible_rect().encloses(window.slot_rect(i)), "Platz %d liegt außerhalb" % i)
	# Ziehen: Gewehr (in der Hand) auf Platz 5
	_combat._trigger = true
	_mouse(at.call(1), true)
	_mouse(at.call(5), false)
	_check(kinds.call() == ["knife", "", "grenade", "", "", "rifle"] and _combat.fighters[1].selected == 5 and _combat.own_selected == 5,
			"Ziehen tauscht nicht: %s" % [kinds.call()])
	_game._process(0.016)
	_check(not _combat._trigger and not _combat._clicked and _combat._shots.is_empty() and _combat.fighters[1].slots[5]["ammo"] == 30, "Inventar schießt")
	_check(_combat._hud.slots[5].get("kind") == "rifle" and _combat._hud.selected == 5, "Slot-Leiste folgt nicht")
	# Klick nimmt in die Hand, Ziehen von einem leeren Platz und ins Leere tut nichts
	_mouse(at.call(2), true)
	_mouse(at.call(2), false)
	_check(_combat.fighters[1].selected == 2 and _combat.own_selected == 2, "Klick nimmt nicht in die Hand")
	_mouse(at.call(1), true)
	_mouse(at.call(2), false)
	_mouse(at.call(2), true)
	_mouse(Vector2(5, 5), false)
	_check(kinds.call() == ["knife", "", "grenade", "", "", "rifle"] and window.is_open(), "leerer Platz gezogen: %s" % [kinds.call()])
	# Zifferntaste über einem Gegenstand
	_mouse(at.call(5), false)
	_press(KEY_3)
	_check(kinds.call() == ["knife", "", "grenade", "rifle", "", ""] and _combat.own_selected == 2, "Taste 3 über Platz 6: %s" % [kinds.call()])
	_mouse(at.call(1), false)
	_press(KEY_3)
	_check(_combat.fighters[1].selected == 3, "Taste 3 über einem leeren Platz wählt nicht")
	# ESC, Klick daneben und Tab schließen
	_press(KEY_ESCAPE)
	_check(not window.is_open() and not GameManager.local_menu_open, "ESC schließt das Inventar nicht")
	_press(KEY_TAB)
	_mouse(Vector2(5, 300), true)
	_check(not window.is_open() and _combat._shots.is_empty(), "Klick daneben schließt nicht oder schießt")
	_press(KEY_TAB)
	_press(KEY_TAB)
	_check(not window.is_open(), "Tab schließt nicht")
	# Tab lange gehalten: Loslassen schließt
	_press(KEY_TAB)
	window._opened_at -= 1000
	_press(KEY_TAB, false)
	_check(not window.is_open(), "Loslassen nach langem Halten schließt nicht")
	# Pausenmenü, Tod und Rundenende schließen; dann geht es auch nicht auf
	for way: String in ["Menü", "Tod", "Ende"]:
		_press(KEY_TAB)
		_mouse(at.call(3), true)
		_check(window.is_open(), "geht nicht auf: " + way)
		match way:
			"Menü":
				GameManager.local_menu_open = true
			"Tod":
				_game._alive.erase(1)
			"Ende":
				_game._state = _game.State.DONE
		_game._process(0.016)
		window._process(0.016)
		_check(not window.is_open() and window._pressed == -1, "bleibt offen: " + way)
		_mouse(at.call(1), false)
		_press(KEY_TAB)
		_check(not window.is_open() and kinds.call()[3] == "rifle", "geht auf: " + way)
		GameManager.local_menu_open = false
		if not _game._alive.has(1):
			_game._alive.append(1)
		_game._state = _game.State.RUNNING
		_game._process(0.016)
	await get_tree().process_frame


# --- Teams: Aufteilung je Spielerzahl -----------------------------------------------------------------

func _test_team_sizes() -> void:
	var info := MinigameRegistry.get_info("battle_royale")
	_check(info.resource_path in MinigameRegistry.MINIGAMES and not info.off_by_default, "Battle Royale ist im Menü nicht anfangs an")
	_check(info.title == "Mongo Royale", "heißt " + info.title)
	_check(info.record == MinigameInfo.Record.NONE, "Battle Royale hat einen Rekord")
	_check(info.mutations.size() == 1 and info.get_mutation("turbo") != null, "Mutation Turbo fehlt")
	for text: String in [info.title, info.description, info.controls]:
		_check(not text.to_lower().contains("fortnite"), "geschützter Name: " + text)
	CmdLine.get_args().erase("mode")
	# Spielerzahl -> mögliche Teamgrößen (1 = solo)
	var expected := { 1: [1], 2: [1], 3: [1], 4: [1, 2], 5: [1], 6: [1, 2, 3], 7: [1], 8: [1, 2] }
	for n: int in expected:
		_check(_drawn_sizes(info, n) == expected[n], "%d Spieler: Teamgrößen %s" % [n, _drawn_sizes(info, n)])
		CmdLine.get_args()["mode"] = "team"
		var forced: Array = expected[n] if expected[n].size() == 1 else expected[n].slice(1)
		_check(_drawn_sizes(info, n) == forced, "%d Spieler, --mode team: %s" % [n, _drawn_sizes(info, n)])
		CmdLine.get_args()["mode"] = "solo"
		_check(_drawn_sizes(info, n) == [1], "%d Spieler, --mode solo" % n)
		CmdLine.get_args().erase("mode")
	CmdLine.get_args()["mode"] = "team"
	for size: int in [2, 3]:
		CmdLine.get_args()["team-size"] = str(size)
		_check(_drawn_sizes(info, 6) == [size], "--team-size %d: %s" % [size, _drawn_sizes(info, 6)])
	CmdLine.get_args().erase("team-size")
	CmdLine.get_args().erase("mode")
	# Die anderen Minispiele teilen auf wie immer
	for path: String in MinigameRegistry.MINIGAMES:
		var other: MinigameInfo = load(path)
		# uneven_teams teilt absichtlich auch ungleich auf (z. B. 3 gegen 2), dafür gilt die Rechnung unten nicht
		if other == info or other.uneven_teams:
			continue
		if other.uneven_teams:
			continue  # teilt Teams selbst ein (Teams.team_counts)
		_check(other.team_sizes.is_empty(), other.id + " hat Teamgrößen")
		for n in range(1, 9):
			var sizes := {}
			if other.supports_teams and other.uneven_teams:
				# Ungleiche Teams: n / count, bei Rest auch eins mehr
				for count in Teams.team_counts(n, true):
					if count <= other.max_teams:
						sizes[n / count] = true
						if n % count != 0:
							sizes[n / count + 1] = true
			for count in range(2, other.max_teams + 1):
				if other.supports_teams and not other.uneven_teams and n % count == 0 and n / count >= 2 and (other.team_size == 0 or n / count == other.team_size):
					sizes[n / count] = true
			if other.supports_solo or sizes.is_empty():
				sizes[1] = true
			var all := sizes.keys()
			all.sort()
			_check(_drawn_sizes(other, n) == all, "%s mit %d Spielern: %s statt %s" % [other.id, n, _drawn_sizes(other, n), all])


## Welche Teamgrößen kommen für so viele Spieler vor?
func _drawn_sizes(info: MinigameInfo, n: int) -> Array:
	var sizes := {}
	var ids: Array[int] = []
	ids.assign(range(1, n + 1))
	for i in 60:
		var count: int = GameManager._choose_team_count(info, n)
		if count == 0:
			sizes[1] = true
			continue
		var all: Array = []
		for team: Array in Teams.make_teams(ids, count):
			sizes[team.size()] = true
			all.append_array(team)
		all.sort()
		_check(all == ids, "Aufteilung %s" % [all])
	var list := sizes.keys()
	list.sort()
	return list


# --- Teamrunde -----------------------------------------------------------------------------------------

func _test_team_game() -> void:
	await _test_down()
	await _test_guard()
	await _test_revive()
	await _test_revive_abort()
	await _test_revive_key()
	await _test_team_out()
	await _test_team_leave()
	await _test_team_end()
	_stop()
	_done.append("team")


## Neue Runde im Team; alle gelandet, Teamkollegen von 1 stehen gleich daneben.
func _start_teams(teams: Array) -> void:
	_stop()
	var ids: Array = []
	for team: Array in teams:
		ids.append_array(team)
	ids.sort()
	await _start(ids, teams)
	for id: int in ids:
		_game._phase[id] = _game.Phase.GROUND
	_game._zone.centers.assign([Vector2.ZERO])
	await _reset()
	for i in range(1, teams[0].size()):
		_place(teams[0][i], _spot + Vector3(1.2 * i, 0, 0))
	await _frames()


func _tick(seconds: float) -> void:
	for i in roundi(seconds / 0.05):
		_game._clock += 0.05
		_game._server_tick(0.05)


func _hit(id: int, amount := 500.0, by := 4) -> float:
	var done: float = _game.server_damage(id, amount, _game.Cause.PLAYER, by)
	_game._flush_deaths()
	return done


## Schutz nach dem Umfallen vorzeitig vorbei.
func _unguard(id: int) -> void:
	_revive.downed[id]["guard"] = 0.0


func _left(id: int) -> float:
	return _revive.downed[id]["left"] if _revive.is_down(id) else -1.0


func _test_down() -> void:
	await _start_teams([[1, 2, 3], [4, 5, 6]])
	_check(_game.is_team_mode() and _game._alive_units().size() == 2, "keine Teamrunde")
	_check(_avatars.get_avatar(2).character.get_node("Model/NameTag").visible
			and not _avatars.get_avatar(4).character.get_node("Model/NameTag").visible, "Namen der Mitspieler")
	_give(2, "rifle", 2)
	_give(2, "medkit")
	_combat.fighters[2].select(2)
	_game._health[2] = 40.0
	_check(_combat.server_primary(2, _spot, false) and _combat.fighters[2].is_using(), "Heilen beginnt nicht")
	var items: int = _loot.items.size()
	var stand: float = _combat._hitboxes[2].get_child(0).shape.height
	_hit(2, 60.0)
	_check(_revive.is_down(2) and _game._alive.has(2) and not _game._out_order.has(2), "geht nicht zu Boden")
	_check(_left(2) == 25.0 and _game._health[2] == 0.0, "Restzeit %s" % _left(2))
	_check(_loot.items.size() == items and _combat.fighters[2].slots.count({}) == 3, "Inventar fällt schon am Boden")
	_check(not _combat.fighters[2].is_using(), "Heilen läuft am Boden weiter")
	_check(not _game.can_fight(2), "Liegender darf kämpfen")
	_game._clock += 6.0
	_combat.fighters[2].select(1)
	_check(not _combat.server_primary(2, _chest_at(4), true), "Liegender schießt")
	_combat.fighters[2].select(2)
	_check(not _combat.server_primary(2, _spot, false), "Liegender heilt sich")
	_combat.server_drop(2)
	_loot.spill([Rules.make_item("pistol", 0)], _avatars.position_of(2), 0.0)
	_check(_combat.fighters[2].slots.count({}) == 3 and not _combat.server_interact(2, false, _loot.items.keys().max()), "Liegender hebt auf oder legt ab")
	_game.server_set_vitals(2, 100.0, 100.0)
	_check(_game._health[2] == 0.0, "Heilung stellt Liegenden auf")
	_check(_revive.max_run(2, 8.5) < 3.0 and _revive.max_run(1, 8.5) == 8.5, "rennt am Boden")
	_combat._physics_process(0.016)
	_check(_combat._hitboxes[2].get_child(0).shape.height < stand - 0.5 and _combat._hitboxes[2].collision_layer != 0, "Trefferzone am Boden")
	_check(_avatars.get_avatar(2).forced_anim == "crawl" and _revive._labels.has(2), "Figur liegt nicht")
	# Treffer: je 5 s, nie von Mitspielern
	_tick(2.0)
	var left := _left(2)
	_check(_near(left, 23.0, 0.06), "Uhr am Boden: %s" % left)
	_combat._hurt(2, 50.0, 1)
	_check(_left(2) == left, "Mitspieler verletzt Liegenden")
	_hit(2, 1.0)
	_check(_near(_left(2), left - 5.0), "Treffer kostet nicht 5 s: %s" % _left(2))
	# Wirklicher Schuss auf den Liegenden
	_place(2, _spot + Vector3(0, 0, 4))
	await _frames()
	_game._clock += 1.0
	_give(4, "sniper", 4)
	_check(_combat.server_primary(4, _avatars.position_of(2) + Vector3.UP * 0.5, true) and _near(_left(2), left - 10.0), "Schuss auf Liegenden: %s" % _left(2))
	_game._flush_deaths()
	# Zone: kein Schaden, aber die Uhr läuft doppelt
	_game._zone.centers.assign([Vector2(-1000, 0), Vector2(-1000, 0)])
	_game._clock = 100.0
	_game._health[1] = 100.0
	left = _left(2)
	_tick(2.0)
	_check(_near(_left(2), left - 4.0, 0.15) and _game._health[1] < 97.0, "Zone am Boden: %s s" % (left - _left(2)))
	_check(_revive.is_down(2), "Zone erledigt Liegenden sofort")
	_game._zone.centers.assign([Vector2.ZERO])
	_game._clock = 60.0
	# Erledigt
	items = _loot.items.size()
	_hit(2, 1.0, 5)
	_check(_revive.is_down(2), "zu früh erledigt: %s" % _left(2))
	_hit(2, 1.0, 5)
	_check(not _revive.is_down(2) and not _game._alive.has(2) and _game._phase[2] == _game.Phase.OUT, "Erledigen geht nicht")
	_check(_loot.items.size() == items + 2 and _game.kills_of(5) == 1 and _game.kills_of(4) == 0, "Inventar oder Abschuss beim Erledigen")
	_check(not _revive.server_help(1, 2), "Ausgeschiedenen wiederbelebt")
	_check(_game._alive.size() == 5 and _game._alive_units().size() == 2, "Team lebt nicht weiter")
	# Verbluten: nach 25 s, zählt für den, der ihn umgelegt hat
	_hit(3)
	_tick(24.8)
	_check(_revive.is_down(3), "verblutet zu früh")
	_tick(0.3)
	_check(not _game._alive.has(3) and _game.kills_of(4) == 1, "verblutet nicht")
	# Am Fallschirm getroffen: geschützt bis zur Landung
	_game._phase[5] = _game.Phase.CHUTE
	_hit(5, 500.0, 1)
	_check(not _revive.is_down(5) and _game._health[5] > 0.0, "am Fallschirm getroffen")
	_game._phase[5] = _game.Phase.GROUND
	_hit(5, 500.0, 1)
	_check(_revive.is_down(5), "nach der Landung noch geschützt (Team)")


## Schutz nach dem Umfallen (DOWN_GUARD).
func _test_guard() -> void:
	await _start_teams([[1, 2, 3], [4, 5, 6]])
	_give(4, "smg", 2)
	_place(2, _spot + Vector3(0, 0, 4))
	await _frames()
	# Dauerfeuer über das Umfallen hinweg: Schaden zählt erst nach 1 s wieder
	_game._health[2] = 1.0
	var first_hit := -1.0
	for i in 20: # 1 s in Schritten des Servers
		_game._clock += 0.05
		_combat.server_primary(4, _avatars.position_of(2) + Vector3.UP * 0.5, true)
		_game.server_damage(2, 50.0, _game.Cause.PLAYER, 4)
		_game._server_tick(0.05)
		if not _revive.is_down(2):
			_check(false, "Dauerfeuer legt nicht um oder erledigt im Schutz (Schritt %d)" % i)
			return
	_check(_near(_left(2), 25.0 - 20 * 0.05, 0.06), "Dauerfeuer im Schutz kostet Zeit: %s" % _left(2))
	_check(_hit(2, 50.0) == 0.0 or not _revive.is_guarded(2), "Schutz verlängert sich")
	_tick(0.1)
	_check(not _revive.is_guarded(2), "Schutz endet nicht")
	var left := _left(2)
	_check(_hit(2, 1.0) > 0.0 and _near(_left(2), left - 5.0), "nach dem Schutz zählt ein Treffer nicht")
	for i in 4:
		_hit(2, 1.0)
	_check(not _game._alive.has(2), "nach dem Schutz nicht zu erledigen")

	# Explosion und Rakete: im Schutz nichts, danach 5 s
	_place(3, _spot + Vector3(0, 0, 6))
	await _frames()
	_hit(3)
	var stats: float = _combat.stats["damage"]
	_combat.explode(_avatars.position_of(3) + Vector3.UP, 100.0, 4)
	_check(_left(3) == 25.0 and _combat.stats["damage"] == stats, "Explosion im Schutz: %s" % _left(3))
	_tick(1.05)
	left = _left(3)
	_combat.explode(_avatars.position_of(3) + Vector3.UP, 100.0, 4)
	_check(_near(_left(3), left - 5.0), "Explosion nach dem Schutz: %s" % _left(3))

	# Zone: wirft um, im Schutz läuft die Uhr normal, danach doppelt
	await _start_teams([[1, 2], [4, 5]])
	_game._zone.centers.assign([Vector2(-1000, 0), Vector2(-1000, 0)])
	_game._clock = 100.0
	_game.server_damage(2, 500.0, _game.Cause.ZONE)
	_game._flush_deaths()
	_check(_revive.is_guarded(2) and _game.in_zone_damage(2), "durch die Zone umgefallen, kein Schutz")
	_tick(1.0)
	_check(_near(_left(2), 24.0, 0.11), "Zone im Schutz: %s" % _left(2))
	left = _left(2)
	_tick(1.0)
	_check(_near(_left(2), left - 2.0, 0.11), "Zone nach dem Schutz: %s" % _left(2))

	# Aufhelfen: dauert länger als der Schutz; wer wieder steht, hat keinen
	await _start_teams([[1, 2], [4, 5]])
	_hit(2)
	_check(_revive.server_help(1, 2), "Aufhelfen im Schutz")
	_tick(1.05)
	_check(not _revive.is_guarded(2) and _near(_left(2), 25.0), "Schutz läuft beim Aufhelfen nicht ab")
	_tick(4.1)
	_check(not _revive.is_down(2) and _game._health[2] == 30.0, "steht nicht auf")
	_check(_hit(2, 10.0) == 10.0 and _game._health[2] == 20.0, "nach dem Aufstehen geschützt")
	_hit(2)
	_check(_revive.is_guarded(2) and _left(2) == 25.0, "zweites Umfallen ohne Schutz")
	# Der letzte Stehende: sofort alle raus, auch der eben erst Umgefallene
	_hit(1)
	_check(not _game._alive.has(1) and not _game._alive.has(2), "Schutz hält das Team im Spiel")
	_tick(0.1)
	_check(_game._end_left > 2.0, "Schutz verzögert das Rundenende")
	# Das ganze Team im selben Moment
	await _start_teams([[1, 2], [4, 5]])
	for id: int in [1, 2]:
		_game.server_damage(id, 500.0, _game.Cause.PLAYER, 4)
	_game._flush_deaths()
	_check(_revive.downed.is_empty() and _game._alive == [4, 5], "Team zugleich getroffen")
	# Der letzte Stehende geht, während der andere geschützt liegt
	await _start_teams([[1, 2], [4, 5]])
	_hit(2)
	_leave(1)
	_tick(0.05)
	_check(not _game._alive.has(2) and _game._end_left >= 0.0, "Geschützter ohne Team bleibt im Spiel")
	# Solo: kein Schutz, sofort raus
	_stop()
	await _start([1, 2, 3], [])
	_game._phase[2] = _game.Phase.GROUND
	_hit(2, 500.0, 1)
	_check(_revive.downed.is_empty() and not _game._alive.has(2), "solo geschützt")


func _test_revive() -> void:
	await _start_teams([[1, 2], [4, 5], [3, 6]])
	_give(2, "rifle", 3)
	_hit(2)
	_give(1, "medkit")
	_give(1, "rifle", 2)
	_game._health[1] = 50.0
	_combat.server_primary(1, _spot, false)
	_check(_combat.fighters[1].is_using() and _revive.server_help(1, 2), "Aufhelfen beginnt nicht")
	_check(not _combat.fighters[1].is_using(), "heilt sich beim Aufhelfen")
	_game._clock += 1.0
	_combat.fighters[1].select(1)
	_check(not _combat.server_primary(1, _chest_at(4), false), "schießt beim Aufhelfen")
	var left := _left(2)
	_tick(4.9)
	_check(_revive.is_down(2) and _left(2) == left, "Uhr läuft beim Aufhelfen")
	# Helfer wird getroffen (aber steht noch), Liegender auch: geht weiter
	_hit(1, 10.0)
	_hit(2, 10.0)
	_check(_near(_left(2), left - 5.0) and _revive.downed[2]["helper"] == 1, "Treffer bricht Aufhelfen ab")
	_tick(0.2)
	_check(not _revive.is_down(2) and _game._health[2] == 30.0 and _game._shield[2] == 0.0, "steht nicht wieder: %s" % _game._health[2])
	_check(_game.can_fight(1) and _game.can_fight(2) and _combat.fighters[2].item()["kind"] == "rifle", "kann danach nicht kämpfen")
	_check(_avatars.get_avatar(2).forced_anim == "" and not _revive._labels.has(2), "Figur liegt noch")
	_check(_combat.server_primary(2, _chest_at(4), true), "schießt nach dem Aufstehen nicht")
	# Noch einmal um: wieder volle Zeit
	_hit(2)
	_check(_left(2) == 25.0, "zweites Mal am Boden: %s" % _left(2))


func _test_revive_abort() -> void:
	await _start_teams([[1, 2, 3], [4, 5, 6]])
	_hit(2)
	# Wer nicht darf, auch von ganz nah
	_place(4, _spot + Vector3(1.2, 0, 1))
	await _frames()
	for id: int in [2, 4, 99]:
		_check(not _revive.server_help(id, 2), "%d hilft 2 auf" % id)
	_check(not _revive.server_help(1, 3) and not _revive.server_help(1, 1) and not _revive.server_help(1, 77), "hilft Stehenden auf")
	_game._phase[1] = _game.Phase.CHUTE
	_check(not _revive.server_help(1, 2), "hilft vom Fallschirm aus")
	_game._phase[1] = _game.Phase.GROUND
	# Losgelassen: Fortschritt weg, Uhr läuft weiter
	_revive.server_help(1, 2)
	_tick(4.0)
	_revive.server_help(1, 0)
	_tick(1.5)
	_check(_revive.is_down(2) and _near(_left(2), 23.5, 0.06), "Loslassen: %s" % _left(2))
	_revive.server_help(1, 2)
	_tick(4.5)
	_check(_revive.is_down(2), "Fortschritt bleibt nach dem Loslassen")
	# Zweiter Helfer kommt nicht dazwischen
	_check(not _revive.server_help(3, 2) and _revive.downed[2]["helper"] == 1, "zwei Helfer")
	# Weggelaufen
	_place(1, _spot + Vector3(0, 0, 8))
	_tick(0.1)
	_check(_revive.downed[2]["helper"] == 0 and not _revive.server_help(1, 2), "Aufhelfen aus der Ferne")
	_place(1, _spot)
	# Durch die Wand
	var wall := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.2, 4, 4)
	col.shape = box
	wall.add_child(col)
	_game.add_child(wall)
	wall.global_position = _spot + Vector3(0.6, 1, 0)
	await _frames()
	_check(not _revive.server_help(1, 2), "Aufhelfen durch die Wand")
	wall.free()
	await _frames()
	# Helfer fällt selbst um
	_revive.server_help(1, 2)
	_tick(3.0)
	_hit(1)
	_tick(0.1)
	_check(_revive.is_down(1) and _revive.is_down(2) and _revive.downed[2]["helper"] == 0, "umgefallener Helfer hilft weiter")
	_check(not _revive.server_help(1, 2) and not _revive.server_help(2, 1), "Liegende helfen einander auf")
	# Der Dritte hilft einem nach dem anderen, nie beiden zugleich
	_place(3, _spot + Vector3(0.6, 0, 0))
	await _frames()
	_revive.server_help(3, 2)
	_revive.server_help(3, 1)
	_check(_revive.downed[2]["helper"] == 0 and _revive.downed[1]["helper"] == 3, "hilft zweien zugleich")
	# Im letzten Moment erledigt statt aufgestanden
	_tick(4.9)
	_revive.downed[1]["progress"] = 4.99
	_revive.downed[1]["left"] = 3.0
	_game.server_damage(1, 1.0, _game.Cause.PLAYER, 4)
	_tick(0.2)
	_check(not _game._alive.has(1) and not _revive.is_down(1) and _game._out_order.has(1), "Erledigter steht auf")


## Taste E: hilft auf, hebt nicht auf.
func _test_revive_key() -> void:
	await _start_teams([[1, 2], [4, 5]])
	_hit(2)
	_loot.spill([Rules.make_item("sniper", 4)], _spot + Vector3(0.3, 0, 0), 0.0)
	_game._own_air = false
	_game._clock += 5.0
	for i in 2:
		_game._process(0.016)
	_check(_revive.target == 2 and _combat._hud.prompt == "E halten: S2 aufhelfen", "Hinweis: %s" % _combat._hud.prompt)
	var items: int = _loot.items.size()
	_press_e(true)
	_game._process(0.016)
	_check(_revive.downed[2]["helper"] == 1 and _revive.helping == 2, "E hilft nicht auf")
	_check(_loot.items.size() == items, "E hebt auf statt aufzuhelfen")
	_check(_avatars.get_avatar(1).speed_factor == 0.0 and _avatars.get_avatar(1).forced_anim == "crouch", "Helfer läuft")
	_check(not _game._minimap.mates.is_empty() and _game._minimap.mates[0][2] and _combat._hud.team.size() == 1
			and _combat._hud.team[0]["state"].begins_with("am Boden"), "Mitspieler in der Anzeige: %s" % [_combat._hud.team])
	_tick(2.0)
	_game._process(0.016)
	_check(_combat._hud.progress > 0.3, "Fortschritt: %s" % _combat._hud.progress)
	_press_e(false)
	_game._process(0.016)
	_check(_revive.downed[2]["helper"] == 0 and _revive.helping == 0 and _avatars.get_avatar(1).forced_anim == ""
			and _avatars.get_avatar(1).speed_factor > 0.0, "E loslassen")
	_press_e(true)
	_game._process(0.016)
	_tick(5.1)
	_game._process(0.016)
	_check(not _revive.is_down(2) and _revive.helping == 0 and _combat._hud.team[0]["state"] == "", "E bis zum Ende")
	_press_e(false)
	# Ohne Liegenden hebt E wieder auf
	_game._process(0.016)
	_game._clock += 1.0
	_press_e(true)
	_check(_loot.items.size() == items - 1, "E hebt nicht mehr auf")
	_press_e(false)
	# Eigene Figur am Boden
	_hit(1)
	_game._process(0.016)
	var own: PlayerAvatar = _avatars.get_avatar(1)
	_check(not _combat._hud.active and _combat._hud.down_part > 0.9 and _near(own.speed_factor, Rules.CRAWL_SPEED) and own.jump_factor == 0.0
			and own.forced_anim == "crawl", "eigene Figur am Boden")
	_place(2, _spot + Vector3(0.5, 0, 0))
	await _frames()
	_revive.server_help(2, 1)
	_game._process(0.016)
	_check(_combat._hud.down_text == "S2 hilft dir auf", _combat._hud.down_text)
	_tick(5.1)
	_game._process(0.016)
	_check(_combat._hud.active and _combat._hud.down_part < 0.0 and _near(own.speed_factor, Rules.RUN_SPEED) and own.jump_factor == 1.0
			and own.forced_anim == "" and own.can_crouch, "eigene Figur steht nicht richtig auf")


func _press_e(pressed: bool) -> void:
	var key := InputEventKey.new()
	key.physical_keycode = KEY_E
	key.pressed = pressed
	Input.parse_input_event(key)
	Input.flush_buffered_events()


func _test_team_out() -> void:
	# Zwei liegen, der Dritte fällt: alle drei sofort raus, gleicher Platz
	await _start_teams([[1, 2, 3], [4, 5, 6]])
	_give(2, "pistol", 1)
	var items: int = _loot.items.size()
	_hit(1)
	_hit(2)
	_check(_game._alive.size() == 6 and _revive.downed.size() == 2, "zwei am Boden")
	_hit(3)
	_check(_game._alive == [4, 5, 6] and _revive.downed.is_empty(), "Team nicht raus: %s" % [_game._alive])
	_check(_loot.items.size() == items + 1 and _game.kills_of(4) == 3, "Inventar/Abschüsse beim Team-Aus")
	_check(_game._make_survival_ranking() == [[4, 5, 6], [1, 2, 3]], "Wertung: %s" % [_game._make_survival_ranking()])
	_tick(0.1)
	_check(_game._end_left >= 0.0, "Runde geht mit einem Team weiter")
	# Alle auf einmal (Explosion): niemand bleibt liegen
	await _start_teams([[1, 2], [4, 5], [3, 6]])
	for id: int in [1, 2]:
		_game.server_damage(id, 500.0, _game.Cause.PLAYER, 4)
	_game._flush_deaths()
	_check(not _game._alive.has(1) and not _game._alive.has(2) and _revive.downed.is_empty(), "gleichzeitig getroffen")
	# Zwei Teams im selben Moment: geteilter Platz
	for id: int in [4, 5, 3]:
		_game.server_damage(id, 500.0, _game.Cause.ZONE)
	_game.server_damage(6, 500.0, _game.Cause.ZONE)
	_game._flush_deaths()
	var ranking: Array = _game._make_survival_ranking()
	_check(ranking.size() == 2 and ranking[0].size() == 4 and ranking[1] == [1, 2], "zwei Teams zugleich: %s" % [ranking])
	# Solo: sofort raus
	_stop()
	await _start([1, 2, 3], [])
	for id: int in [1, 2, 3]:
		_game._phase[id] = _game.Phase.GROUND
	_hit(2, 500.0, 1)
	_check(not _game._alive.has(2) and _revive.downed.is_empty(), "solo am Boden")


func _leave(id: int) -> void:
	NetworkManager.players.erase(id)
	_game.on_player_left(id)


func _test_team_leave() -> void:
	# Liegender geht: Inventar fällt, Team spielt weiter
	await _start_teams([[1, 2, 3], [4, 5, 6]])
	_give(2, "smg", 1)
	_hit(2)
	_revive.server_help(1, 2)
	var items: int = _loot.items.size()
	_leave(2)
	_tick(0.1)
	_check(not _revive.is_down(2) and _loot.items.size() == items + 1 and _game._alive.size() == 5, "Liegender geht")
	_check(_game.can_fight(1), "Helfer hängt fest")
	await _frames()
	# Helfer geht
	_place(3, _spot + Vector3(0.5, 0, 0))
	_hit(3)
	_revive.server_help(1, 3)
	_tick(2.0)
	_hit(4, 500.0, 1) # am Boden, 5 und 6 stehen
	_leave(5)
	_tick(0.1)
	_check(_revive.is_down(4), "Team mit Stehendem ist raus")
	# Der letzte Stehende geht: der Liegende ist sofort raus, das andere Team gewinnt
	_leave(6)
	_tick(0.1)
	_check(not _game._alive.has(4) and _game._end_left >= 0.0, "Liegender ohne Team lebt weiter")
	_check(_game._make_survival_ranking()[0] == [1, 2, 3], "Sieger: %s" % [_game._make_survival_ranking()])
	# Helfer geht, ein anderer steht noch
	await _start_teams([[1, 2, 3], [4, 5, 6]])
	_hit(5, 500.0, 1)
	_place(5, _spot + Vector3(0, 0, 6))
	_place(4, _spot + Vector3(0, 0, 7))
	await _frames()
	_check(_revive.server_help(4, 5), "Aufhelfen")
	_leave(4)
	_tick(0.1)
	_check(_revive.is_down(5) and _revive.downed[5]["helper"] == 0, "Helfer ist gegangen")
	# Getroffen und im selben Moment gegangen
	_game.server_damage(6, 500.0, _game.Cause.PLAYER, 1)
	_leave(6)
	_game._flush_deaths()
	_check(not _game._alive.has(5) and not _revive.is_down(6) and _game._out_order[6] < _game._out_order[5], "letzter geht im Sterben")
	# Ein ganzes Team geht vor dem Start
	_stop()
	await _start([1, 2, 3, 4], [[1, 2], [3, 4]])
	for id: int in [1, 2, 3, 4]:
		_game._phase[id] = _game.Phase.GROUND
	_leave(3)
	_leave(4)
	_tick(0.1)
	_check(_game._end_left >= 0.0, "Team spielt allein weiter")
	# Solo zu zweit: Der andere geht schon während Intro oder Countdown
	_stop()
	await _start([1, 2], [])
	_game._state = _game.State.WAITING
	_leave(2)
	_game.start()
	_tick(0.1)
	_check(_game._end_left >= 0.0, "Letzter spielt allein weiter, wenn der andere vor dem Start ging")


func _test_team_end() -> void:
	# Sieg: auch wer liegt oder schon raus ist, gewinnt mit; Punkte fürs ganze Team
	await _start_teams([[1, 2], [3, 4], [5, 6]])
	_hit(3, 500.0, 5)
	_hit(4, 500.0, 5)
	_hit(1, 500.0, 5)
	_unguard(1)
	for i in 5:
		_hit(1, 1.0, 5)
	_check(not _game._alive.has(1) and _game._alive.has(2), "Erledigen")
	_hit(6, 500.0, 2)
	_check(_game._end_left < 0.0, "Ende zu früh")
	_hit(5, 500.0, 2)
	_tick(0.1)
	_check(_game._end_left > 2.0, "kein Ende mit einem Team")
	_tick(3.0)
	_check(_game._state == _game.State.DONE, "Runde endet nicht")
	_check(_game._finale.is_running() and GameManager.round_results.is_empty(), "Schlussbild kommt nicht vor der Ergebnistafel")
	_game.force_finish() # Schlussbild überspringen
	var points := {}
	var places := {}
	for r: Dictionary in GameManager.round_results:
		points[r["id"]] = r["points"]
		places[r["id"]] = r["place"]
	_check(points == { 1: 10, 2: 10, 5: 7, 6: 7, 3: 5, 4: 5 }, "Punkte: %s" % [points])
	_check(places.get(1) == 1 and places.get(6) == 2 and places.get(3) == 3, "Plätze: %s" % [places])
	_check(_game._center_label.text.begins_with("Team Gold gewinnt!"), "Ansage: " + _game._center_label.text)
	# Wer beim Sieg noch liegt, jubelt mit
	await _start_teams([[1, 2], [3, 4]])
	_hit(2)
	_hit(3, 500.0, 1)
	_hit(4, 500.0, 1)
	_tick(3.0)
	_check(_revive.downed.is_empty() and _avatars.get_avatar(2).forced_anim == "cheer" and _avatars.get_avatar(1).forced_anim == "cheer", "Liegender Sieger jubelt nicht")
	# Zeitlimit: wer noch lebt, teilt sich den Platz
	await _start_teams([[1, 2], [3, 4], [5, 6]])
	_hit(5, 500.0, 1)
	_hit(6, 500.0, 1)
	_hit(3, 500.0, 1)
	_game._zone.centers.assign([Vector2(_spot.x, _spot.z)])
	_game._finish_game()
	_check(_game._make_survival_ranking() == [[1, 2, 3, 4], [5, 6]], "Zeitlimit: %s" % [_game._make_survival_ranking()])


# --- Messer: Treffer vorn in Reichweite, nicht hinten, nicht durch Wände, fällt nie heraus -------------

func _test_knife() -> void:
	await _reset()
	_place(1, _spot)
	_place(2, _spot + Vector3(0, 0, -1.5))
	await _frames()
	_check(Rules.is_knife(_combat.fighters[1].item()) and _combat.fighters[1].selected == Rules.KNIFE_SLOT, "Messer nicht in der Hand")
	_combat._shots.clear()
	_check(_combat.server_primary(1, _chest_at(2), false) and _near(_game._health[2], 80.0), "Stich: %s" % _game._health[2])
	_check(_combat._shots.size() == 1 and _combat._shots[0][2].size() == 1, "Stich nicht gemeldet: %s" % [_combat._shots])
	_check(not _combat.server_primary(1, _chest_at(2), false) and _near(_game._health[2], 80.0), "Stich ohne Pause")
	_game._clock += 1.0
	_check(_combat.server_primary(1, _spot + Vector3(0, 1.4, 5.0), false) and _near(_game._health[2], 80.0), "trifft nach hinten")
	_game._clock += 1.0
	_place(2, _spot + Vector3(0, 0, -2.6))
	await _frames()
	_combat.server_primary(1, _chest_at(2), false)
	_check(_near(_game._health[2], 80.0), "trifft zu weit")
	# Durch die Hauswand: einer außen an der Nordwand, einer innen bei der Kiste
	var chest: Vector3 = _loot.chests[0]["pos"]
	_place(1, chest + Vector3(0, 0, -1.9))
	_place(2, chest)
	await _frames()
	_game._clock += 1.0
	_combat.server_primary(1, _chest_at(2), false)
	_check(_near(_game._health[2], 80.0), "Stich durch die Wand")
	# Ausgeschieden: das Messer bleibt nicht liegen
	_place(1, _spot)
	_place(2, _spot + Vector3(0, 0, 5))
	_give(2, "pistol", 1)
	var count: int = _loot.items.size()
	_game.server_damage(2, 500.0, _game.Cause.PLAYER, 1)
	_game._flush_deaths()
	_check(_loot.items.size() == count + 1, "Inventar mit Messer: %d" % (_loot.items.size() - count))
	_check(not _loot.items.values().any(func(i: Dictionary) -> bool: return Rules.is_knife(i["item"])), "Messer liegt in der Welt")
	_combat.server_drop(1)
	_check(Rules.is_knife(_combat.fighters[1].slots[0]), "Messer abgelegt")
	await _frames()
