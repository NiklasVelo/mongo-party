extends Node
## Tests vom Battle Royale ohne Fenster (als Szene, weil das Spiel die Autoloads braucht):
##   godot --headless --path . res://tools/battle_royale_test.tscn
## Endet mit 0 (alles gut) oder 1. Der Weg über das echte Netz: tools/battle_royale_lauf.sh

const CmdLine := preload("res://core/cmdline.gd")
const Rules := preload("res://minigames/battle_royale/br_rules.gd")
const BrFighter := preload("res://minigames/battle_royale/br_fighter.gd")
const BrLoot := preload("res://minigames/battle_royale/br_loot.gd")
const BrMap := preload("res://minigames/battle_royale/br_map.gd")
const ROLLS := 20000

var _failed := 0
var _checks := 0
var _rng := RandomNumberGenerator.new()
var _game: Node
var _combat: Node
var _loot: Node
var _avatars: Node
## Freie, ebene Stelle (zugefrorener See)
var _spot := Vector3.ZERO


func _ready() -> void:
	_rng.seed = 42
	_test_rolls()
	_test_damage()
	_test_fighter()
	await _test_game()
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
	# Joshs Häufigkeiten und die Stufen im Wortlaut
	_check(Rules.WEAPONS.keys().map(func(k: String) -> float: return Rules.WEAPONS[k]["chance"]) == [25.0, 20.0, 20.0, 20.0, 10.0, 5.0], "Häufigkeit der Waffen")
	_check(Rules.RARITY_WEIGHTS == [35.0, 30.0, 20.0, 11.0, 4.0], "Häufigkeit der Stufen")
	var items := {}
	for i in ROLLS:
		var item := Rules.roll_item(_rng)
		items[item["kind"]] = true
		_check(item["count"] <= Rules.ITEMS[item["kind"]]["stack"], "Fundstelle mit zu vielen " + item["kind"])
	_check(items.size() == 4, "nicht vier Gegenstände")
	for i in 200:
		var chest := Rules.roll_chest(_rng)
		_check(chest.size() == 2 and Rules.is_weapon(chest[0]) and not Rules.is_weapon(chest[1]), "Kiste: %s" % [chest])
	# Lootdrops: zwei oder drei, immer lila oder goldene Waffe und Heilung oder Schild
	var counts := {}
	for i in 1000:
		var drop := Rules.roll_drop(_rng)
		_check(drop.size() == 2 and Rules.is_weapon(drop[0]) and drop[0]["rarity"] >= Rules.Rarity.PURPLE and drop[0]["kind"] != "pistol"
				and drop[1]["kind"] in ["medkit", "bandage", "shield"], "Lootdrop: %s" % [drop])
		_check(drop[0]["kind"] != "rocket" or drop[0]["rarity"] == Rules.Rarity.GOLD, "lila Raketenwerfer")
		var times := Rules.roll_drop_times(_rng)
		counts[times.size()] = true
	_check(counts.size() == 2 and counts.has(2) and counts.has(3), "Lootdrops je Runde: %s" % [counts.keys()])
	# Netzformat
	var list := [Rules.make_item("rocket", 4), {}, Rules.make_item("grenade", -1, 3)]
	_check(Rules.unpack(Rules.pack(list)) == list, "Gegenstände gehen im Netz kaputt")
	_check(Rules.unpack(PackedInt32Array([99, 0, 0, 0, 0])) == [{}], "unbekannte Art aus dem Netz")


func _test_damage() -> void:
	var josh := { # Schaden, Kugeln, Magazin, Pause, Nachladen
		"pistol": [25, 1, 12, 0.25, 1.2], "smg": [12, 1, 30, 0.08, 1.8], "rifle": [22, 1, 30, 0.15, 2.2],
		"shotgun": [11, 8, 5, 0.9, 3.0], "sniper": [110, 1, 5, 1.5, 2.5], "rocket": [100, 1, 1, 0.5, 3.0],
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
	_check(f.slots.size() == 5 and not f.try_fire(1.0), "leere Hände schießen")
	f.take_in(Rules.make_item("rifle", 2))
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
	f.select(0)
	_check(f.item()["ammo"] == 29, "Platzwechsel bricht Nachladen nicht ab")
	_check(not f.select(5) and not f.select(-1) and f.selected == 0, "Platz 6 gewählt")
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
	_check(q.try_fire(1.0) and q.select(1) and not q.try_fire(1.2), "Waffentausch umgeht die Feuerrate")
	# Stapel, voller Rucksack, Tausch
	var g := BrFighter.new()
	_check(g.take_in(Rules.make_item("grenade", -1, 2)).is_empty() and g.take_in(Rules.make_item("grenade", -1, 2)).is_empty()
			and g.slots[0]["count"] == 3 and g.slots[1]["count"] == 1, "Granaten stapeln: %s" % [g.slots])
	for kind: String in ["pistol", "smg", "shotgun"]:
		g.take_in(Rules.make_item(kind, 0))
	_check(not g.slots.has({}), "Plätze: %s" % [g.slots])
	_check(g.take_in(Rules.make_item("grenade", -1, 3)).get("count") == 1 and g.slots[1]["count"] == 3, "Rest bleibt liegen")
	_check(g.take_in(Rules.make_item("grenade", -1, 1)).get("count") == 1 and g.slots[0]["count"] == 3, "voller Stapel getauscht")
	g.select(2)
	_check(g.take_in(Rules.make_item("rifle", 4)).get("kind") == "pistol" and g.item()["kind"] == "rifle", "Tausch mit dem gewählten Platz")
	_check(g.drop_selected()["kind"] == "rifle" and g.item().is_empty() and g.drop_all().size() == 4, "Ablegen")
	# Heilung und Schild
	var h := BrFighter.new()
	h.take_in(Rules.make_item("bandage", -1, 2))
	_check(not h.start_use(0.0, 100.0, 0.0), "Verband bei vollem Leben")
	_check(h.start_use(0.0, 50.0, 0.0) and h.tick(1.9) == "" and not h.start_use(1.0, 50.0, 0.0), "Verband zu früh fertig")
	_check(h.tick(2.0) == "bandage" and h.slots[0]["count"] == 1 and h.tick(9.0) == "", "Verband")
	h.start_use(10.0, 50.0, 0.0)
	h.select(1)
	_check(h.tick(20.0) == "" and h.slots[0]["count"] == 1, "Platzwechsel bricht Heilen nicht ab")
	_check(BrFighter.apply_use("bandage", 50.0, 0.0) == [80.0, 0.0] and BrFighter.apply_use("bandage", 90.0, 5.0) == [100.0, 5.0]
			and BrFighter.apply_use("medkit", 1.0, 7.0) == [100.0, 7.0] and BrFighter.apply_use("shield", 40.0, 30.0) == [40.0, 80.0]
			and BrFighter.apply_use("shield", 40.0, 70.0) == [40.0, 100.0], "Wirkung von Heilung und Schild")
	_check(Rules.ITEMS["bandage"]["use"] == 2.0 and Rules.ITEMS["medkit"]["use"] == 5.0 and Rules.ITEMS["shield"]["use"] == 3.0
			and Rules.ITEMS["grenade"]["stack"] == 3 and Rules.ITEMS["bandage"]["stack"] == 3 and Rules.ITEMS["medkit"]["stack"] == 1
			and Rules.ITEMS["shield"]["stack"] == 2, "Joshs Werte der Gegenstände")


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
	NetworkManager.mode = NetworkManager.Mode.HOST
	for id in [1, 2, 3, 4]:
		NetworkManager.players[id] = { "name": "S%d" % id, "color": id, "ready": true, "order": id, "cosmetics": {} }
	GameManager._start_round()
	await get_tree().process_frame
	_game = GameManager.minigame
	_combat = _game.get_node("Combat")
	_loot = _game.get_node("Loot")
	_avatars = _game.get_node("Avatars")
	var map: RefCounted = _game.get("_map")
	_spot = Vector3(26, map.ground_y(26, -104) + 0.02, -104)
	GameManager._set_phase(GameManager.Phase.PLAYING)
	# Uhr und Schritte macht der Test
	_game.set_process(false)
	_game.set_physics_process(false)
	for id: int in _avatars.avatars:
		_avatars.get_avatar(id).set_physics_process(false)
	_game._clock = 30.0

	await _test_spots(map)
	_test_not_landed()
	for id in [1, 2, 3, 4]:
		_game._phase[id] = _game.Phase.GROUND
	await _test_loot()
	await _test_drops()
	await _test_shots()
	await _test_explosions()
	await _test_vitals()
	await _test_out()
	await _test_local()
	GameManager._on_disconnected("")
	NetworkManager.mode = NetworkManager.Mode.OFFLINE


func _place(id: int, pos: Vector3) -> void:
	_avatars.force_position(id, pos)
	_avatars.get_avatar(id).global_position = pos


## Alle nach _spot: 1 in der Mitte, die anderen weit weg.
func _reset() -> void:
	for id: int in [1, 2, 3, 4]:
		_place(id, _spot + Vector3(0, 0, 0) if id == 1 else _spot + Vector3(id * 2.0 - 6.0, 0, 11))
		_game._health[id] = 100.0
		_game._shield[id] = 0.0
		_combat.fighters[id] = BrFighter.new()
	_game._clock += 10.0
	await _frames()


func _frames() -> void:
	for i in 3:
		await get_tree().physics_frame


func _give(id: int, kind: String, rarity := -1, count := 1) -> void:
	_combat.fighters[id].take_in(Rules.make_item(kind, rarity, count))


func _chest_at(id: int) -> Vector3:
	return _avatars.position_of(id) + Vector3.UP * 1.0


func _test_spots(map: RefCounted) -> void:
	_check(_loot.chests.size() == 40, "%d Kisten" % _loot.chests.size())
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
	_check(_combat.fighters[1].slots.filter(func(s: Dictionary) -> bool: return not s.is_empty()).size() == 1
			and _combat.fighters[2].slots.count({}) == 5, "Inventar nach dem Aufheben")
	# Nicht durch die Hauswand: außen an der Nordwand, Kiste innen
	_place(1, chest + Vector3(0, 0, -1.9))
	await _frames()
	_loot.chests[0]["open"] = false
	_game._clock += 1.0
	_check(not _combat.server_interact(1, true, 0), "Kiste durch die Wand geöffnet")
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
	_check(_loot.chests.size() == 43 and _loot.open_drops().size() == 3, "%d Lootdrops" % (_loot.chests.size() - 40))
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
	_combat.fighters[2].select(1)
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
	_check(_combat.own_slots[0].get("kind") == "rifle" and _combat._hud.active, "Anzeige kennt das Inventar nicht")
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
	_check(_combat.own_selected == 1 and _combat.fighters[1].selected == 1, "Taste 2 wählt nicht Platz 2")
	key.physical_keycode = KEY_G
	_combat._unhandled_input(key)
	_check(_combat.fighters[1].item().is_empty(), "G legt nicht ab")
	_place(1, _spot)
	_game._process(0.016)
	_check(not _combat._target.is_empty() and _combat._target["text"] == "Sniper (Lila)" and _combat._hud.prompt == "E: Sniper (Lila)"
			and _combat._target["color"] == Rules.RARITY_COLORS[3], "Stufe beim Aufheben: %s" % _combat._target)
	_game._clock += 1.0
	key.physical_keycode = KEY_E
	_combat._unhandled_input(key)
	_check(_combat.fighters[1].item().get("kind") == "sniper", "E hebt nicht auf")
	# Der Server bleibt beim Wort: Anzeige folgt ihm
	_combat.server_tick(0.1)
	_check(_combat.own_slots == _combat.fighters[1].slots, "Anzeige weicht vom Server ab")
	for i in 3:
		_game._process(0.016)
		await get_tree().process_frame
