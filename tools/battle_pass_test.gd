extends Node
## Test des Battle Passes ohne Fenster (als Szene, weil der Weg über den Server die Autoloads braucht):
##   godot --headless --path . res://tools/battle_pass_test.tscn
## Prüft Stufen und Belohnungen, EP aus Runden und Partien, Aufstieg mit Vergabe, Speichern auf dem
## Server (auch nach Neustart), dass der Client nichts dazuschummeln kann, und das Fenster.
## Endet mit 0 (alles gut) oder 1.

const BattlePass := preload("res://core/battle_pass/battle_pass.gd")
const PlayerStore := preload("res://core/player_store.gd")
const PlayerIdentity := preload("res://core/player_identity.gd")
const Stats := preload("res://core/cosmetics/cosmetic_stats.gd")
const Registry := preload("res://core/cosmetics/cosmetic_registry.gd")
const Cosmetic := preload("res://core/cosmetics/cosmetic.gd")
const BattlePassPanel := preload("res://ui/battle_pass_panel.gd")
const FILE := "user://battle_pass_test.json"
const A := "aaaa1111111111111111111111111111"
const B := "bbbb1111111111111111111111111111"
const ME := 1 # eigene ID ohne Verbindung (Host)
const OTHER := 2

var _failed := 0
var _checks := 0


func _ready() -> void:
	await get_tree().process_frame # erst ganz im Baum (Meldungen spielen einen Ton)
	_clean()
	_test_rewards()
	_test_tiers()
	_test_normalize()
	_test_xp()
	_test_advance()
	_test_store()
	_test_no_cheating()
	_test_server()
	await _test_banner()
	await _test_panel()
	_clean()
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


func _clean() -> void:
	for ending: String in ["", ".neu", ".kaputt"]:
		if FileAccess.file_exists(FILE + ending):
			DirAccess.remove_absolute(FILE + ending)


func _result(id: int, place: int, points: int) -> Dictionary:
	return { "id": id, "name": "Spieler %d" % id, "place": place, "points": points }


## 40 Stufen, jede mit Belohnung; Kosmetik gibt es, Seltenes ist selten und spät.
func _test_rewards() -> void:
	var slots := {}
	var seen := {}
	for tier in range(1, BattlePass.TIERS + 1):
		_check(BattlePass.REWARDS.has(tier), "Stufe %d hat keine Belohnung" % tier)
		var reward: Variant = BattlePass.REWARDS.get(tier)
		if reward is String:
			var cosmetic := BattlePass.reward_cosmetic(tier)
			_check(cosmetic != null, "Belohnung „%s“ auf Stufe %d gibt es nicht" % [reward, tier])
			if cosmetic == null:
				continue
			_check(not seen.has(cosmetic.id), cosmetic.id + " doppelt im Pass")
			seen[cosmetic.id] = tier
			slots.get_or_add(cosmetic.slot, []).append(tier)
			_check(cosmetic.source == "pass" and cosmetic.unlock_type == "pass" and cosmetic.unlock_count == tier,
					cosmetic.id + " gibt es nicht nur im Pass (oder auf einer anderen Stufe)")
			_check(BattlePass.tier_of(cosmetic.id) == tier, "tier_of(%s) falsch" % cosmetic.id)
		else:
			_check(reward is int and reward > 0, "Stufe %d: Münzen fehlen" % tier)
	_check(BattlePass.REWARDS.size() == BattlePass.TIERS, "Belohnungen außerhalb der 40 Stufen")
	# Stücke nur für den Pass stehen genau auf ihrer Stufe
	for cosmetic in Registry.all():
		_check(cosmetic.source in Cosmetic.SOURCES, cosmetic.id + " ohne Quelle")
		if cosmetic.source == "pass":
			_check(seen.get(cosmetic.id, 0) == cosmetic.unlock_count,
					"%s: Stufe in der Datei (%d) passt nicht zum Pass" % [cosmetic.id, cosmetic.unlock_count])
	for id: String in ["wollmuetze_rot", "wollmuetze_blau", "wollmuetze_gruen", "wollmuetze_gelb"]:
		_check(seen.has(id), id + " fehlt im Pass")
	# Flugzeuge viel seltener als Kopfsachen, und erst spät
	var planes: Array = slots.get(Cosmetic.PLANE_SLOT, [])
	var karts: Array = slots.get(Cosmetic.KART_SLOT, [])
	var heads: int = slots.get("hair", []).size()
	_check(planes.size() == 1 and heads >= 4 * planes.size(), "Flugzeuge nicht selten genug")
	_check(karts.size() <= 2 and karts.size() > planes.size(), "Autos nicht zwischen Flugzeug und Kopfsachen")
	_check(planes.min() >= 35 and karts.min() >= 15, "Seltenes kommt zu früh")
	_check(BattlePass.reward_cosmetic(planes[0]).rarity == "legendary", "Flugzeug nicht legendär")
	_check(BattlePass.reward_text(1) == "50 Mongo-Münzen", "Text der Münzen: " + BattlePass.reward_text(1))
	_check(BattlePass.reward_coins(BattlePass.TIERS + 3) == BattlePass.BONUS_COINS, "Bonusstufe ohne Münzen")


## Kosten steigen, Umrechnung EP <-> Stufe passt an jeder Grenze.
func _test_tiers() -> void:
	_check(BattlePass.tier_for_xp(0) == 0, "Start nicht auf Stufe 0")
	for tier in range(1, BattlePass.TIERS + 6):
		var xp := BattlePass.xp_for_tier(tier)
		_check(BattlePass.tier_for_xp(xp) == tier, "Stufe %d bei genau genug EP nicht erreicht" % tier)
		_check(BattlePass.tier_for_xp(xp - 1) == tier - 1, "Stufe %d ein EP zu früh" % tier)
		if tier > 1 and tier <= BattlePass.TIERS:
			_check(BattlePass.tier_cost(tier) > BattlePass.tier_cost(tier - 1), "Stufe %d nicht teurer" % tier)
	var state := BattlePass.progress(BattlePass.xp_for_tier(3) + 7)
	_check(str(state) == str([7, BattlePass.tier_cost(4)]), "Fortschritt bis zur nächsten falsch: %s" % [state])
	# Ganzer Pass: grob 400 bis 500 Runden (rund 50 Partien), nicht an einem Abend
	var rounds := BattlePass.xp_for_tier(BattlePass.TIERS) / float(BattlePass.round_xp(4, false, 120))
	_check(rounds > 300 and rounds < 700, "Pass dauert %d Runden" % rounds)


## Kaputtes und Fremdes wird zu einem gültigen Stand.
func _test_normalize() -> void:
	for raw: Variant in [null, 5, "x", [], {}, { "xp": "viel" }, { "xp": -5, "coins": INF }, { "xp": NAN }]:
		var data := BattlePass.normalize(raw)
		_check(data == { "xp": 0, "tier": 0, "coins": 0, "earned": 0 }, "Kaputter Pass wird nicht leer: %s" % [raw])
	var data := BattlePass.normalize({ "xp": BattlePass.xp_for_tier(2), "tier": 30, "coins": 12.0 })
	_check(data["tier"] == 2 and data["coins"] == 12, "vergebene Stufe nicht durch EP begrenzt")
	_check(Stats.normalize(null)["pass"]["xp"] == 0, "Kosmetik-Stand ohne Pass")
	_check(Stats.normalize({ "pass": { "xp": 500 } })["pass"]["xp"] == 500, "Pass geht beim Normalisieren verloren")


func _test_xp() -> void:
	_check(BattlePass.round_xp(0, false, 0.0) == BattlePass.XP_ROUND, "Runde ohne alles")
	_check(BattlePass.round_xp(10, true, 0.0) == BattlePass.XP_ROUND + 10 + BattlePass.XP_WIN, "Punkte und Sieg")
	_check(BattlePass.round_xp(0, false, 61.0) == BattlePass.XP_ROUND + 2 * BattlePass.XP_PER_MINUTE, "Spielzeit")
	_check(BattlePass.round_xp(0, false, 99999.0) == BattlePass.XP_ROUND + BattlePass.MAX_MINUTES * BattlePass.XP_PER_MINUTE,
			"Spielzeit nicht begrenzt")
	_check(BattlePass.round_xp(-50, false, -10.0) == BattlePass.XP_ROUND, "Negatives zählt")
	_check(BattlePass.match_xp(true) == BattlePass.XP_MATCH + BattlePass.XP_MATCH_WIN, "Partiesieg")


## Aufstieg vergibt jede Stufe genau einmal; Vorhandenes gibt Münzen.
func _test_advance() -> void:
	var data := Stats.normalize(null)
	BattlePass.add_xp(data, BattlePass.xp_for_tier(2))
	var reached := BattlePass.advance(data)
	_check(str(reached) == str([1, 2]), "Stufen 1 und 2 nicht erreicht: %s" % [reached])
	_check(data["unlocked"].has("wollmuetze_rot"), "Rote Wollmütze nicht vergeben")
	_check(data["pass"]["coins"] == 50 and data["pass"]["earned"] == 50, "Münzen aus Stufe 1 fehlen")
	_check(BattlePass.advance(data).is_empty() and data["pass"]["coins"] == 50, "Stufe doppelt vergeben")
	# Spaghettibart schon über den Erfolg: Münzen statt Stück
	data["unlocked"].append("spaghettibart")
	BattlePass.add_xp(data, BattlePass.tier_cost(3) + BattlePass.tier_cost(4))
	_check(str(BattlePass.advance(data)) == str([3, 4]), "Stufen 3 und 4 nicht erreicht")
	_check(data["pass"]["coins"] == 50 + 50 + BattlePass.OWNED_COINS, "Ersatz für Vorhandenes falsch: %d" % data["pass"]["coins"])
	_check(data["unlocked"].count("spaghettibart") == 1, "Vorhandenes doppelt eingetragen")
	# Ganz durch und zwei Bonusstufen
	var full := Stats.normalize(null)
	BattlePass.add_xp(full, BattlePass.xp_for_tier(BattlePass.TIERS + 2))
	_check(BattlePass.advance(full).size() == BattlePass.TIERS + 2, "nicht alle Stufen erreicht")
	for tier in BattlePass.REWARDS:
		if BattlePass.REWARDS[tier] is String:
			_check(full["unlocked"].has(BattlePass.REWARDS[tier]), "%s nach dem ganzen Pass nicht frei" % BattlePass.REWARDS[tier])
	var coins := 2 * BattlePass.BONUS_COINS
	for tier in BattlePass.REWARDS:
		coins += BattlePass.reward_coins(tier)
	_check(full["pass"]["coins"] == coins, "Münzen nach dem ganzen Pass: %d statt %d" % [full["pass"]["coins"], coins])
	# Wollmütze nur über den Pass, nicht über Runden
	var rounds_only := Stats.normalize(null)
	rounds_only["counts"]["rounds"] = 1000
	_check(not Stats.collect_unlocks(rounds_only).any(func(c: Cosmetic) -> bool: return c.id.begins_with("wollmuetze")),
			"Wollmütze ohne Pass frei")
	_check(str(BattlePass.fresh_tiers(["zylinder", "battle_pass:12", "battle_pass:x", 5])) == str([12]), "fresh_tiers")


## Speicher des Servers: Runde und Partie geben EP, Doppeltes nicht, alles bleibt nach Neustart.
func _test_store() -> void:
	_clean()
	var store := PlayerStore.new(FILE)
	_check(store.join(A, "Anna"), "Anmeldung")
	var results := [_result(1, 1, 10), _result(2, 2, 7)]
	var counted := store.add_round(A, results, 1, "flieger", false, "r1", 150.0)
	var xp: int = store.get_progress(A)["pass"]["xp"]
	_check(xp == BattlePass.round_xp(10, true, 150.0), "EP einer gewonnenen Runde: %d" % xp)
	_check(store.add_round(A, results, 1, "flieger", false, "r1", 150.0).is_empty(), "dieselbe Runde zählt doppelt")
	_check(store.get_progress(A)["pass"]["xp"] == xp, "doppelte Runde gibt EP")
	_check(counted.has("tiers") and counted["tiers"].is_empty(), "Stufe nach einer Runde: %s" % [counted])
	store.add_round(A, [_result(1, 2, 7), _result(2, 1, 10)], 1, "flieger", false, "r2", 0.0)
	xp += BattlePass.round_xp(7, false, 0.0)
	_check(store.get_progress(A)["pass"]["xp"] == xp, "EP einer verlorenen Runde")
	var lonely := store.add_round(A, [_result(1, 1, 10)], 1, "flieger", false, "r3", 60.0)
	_check(lonely.is_empty() and store.get_progress(A)["pass"]["xp"] == xp, "allein gespielte Runde gibt EP")
	store.add_match(A, [{ "name": "Anna", "total": 17 }, { "name": "Bert", "total": 17 }], "Anna", "m1")
	xp += BattlePass.match_xp(false)
	_check(store.get_progress(A)["pass"]["xp"] == xp, "EP einer Partie (Gleichstand, kein Sieg)")
	# Bis Stufe 2: Wollmütze kommt mit
	var data := store.get_progress(A)
	var rounds := 0
	var reported: Array[int] = []
	while BattlePass.tier_for_xp(store.get_progress(A)["pass"]["xp"]) < 2 and rounds < 50:
		rounds += 1
		reported.append_array(store.add_round(A, results, 1, "flieger", false, "s%d" % rounds, 0.0)["tiers"])
	_check(str(reported) == str([1, 2]), "Stufen falsch gemeldet: %s" % [reported])
	data = store.get_progress(A)
	_check(data["pass"]["tier"] == 2 and data["unlocked"].has("wollmuetze_rot"), "Stufe 2 ohne Wollmütze")
	# Neustart des Servers: alles noch da
	var again := PlayerStore.new(FILE)
	_check(again.get_progress(A)["pass"] == data["pass"], "Pass nach Neustart anders")
	_check(again.get_progress(A)["unlocked"].has("wollmuetze_rot"), "Wollmütze nach Neustart weg")
	_check(again.get_progress(B)["pass"]["xp"] == 0, "Unbekannter hat EP")
	# Umstellung auf einen neuen Rechner: Pass des alten Standes gilt
	again.join(B, "Anna neu")
	_check(again.link(B, A) == "" and again.get_progress(B)["pass"] == data["pass"], "Pass nach Umstellung weg")


## Alter lokaler Stand (Übernahme) bringt keine EP, keine Stufen und keine Münzen mit.
func _test_no_cheating() -> void:
	_clean()
	var store := PlayerStore.new(FILE)
	store.join(A, "Anna")
	var raw := Stats.normalize(null)
	raw["pass"] = { "xp": 999999, "tier": 40, "coins": 99999, "earned": 99999 }
	raw["unlocked"].append("wollmuetze_gelb")
	_check(store.import_progress(A, raw), "Übernahme abgelehnt")
	var data := store.get_progress(A)
	_check(data["pass"]["xp"] == 0 and data["pass"]["coins"] == 0, "Übernahme bringt Pass-Fortschritt mit")
	# Bekannte Kennungen nimmt die Übernahme an (alter lokaler Stand): Das Stück, nicht die Stufe
	_check(BattlePass.tier_for_xp(data["pass"]["xp"]) == 0, "Übernahme bringt Stufen")


## Über den Server: Spielzeit gemessen, Stufe kommt beim Client an, Meldung erscheint.
func _test_server() -> void:
	_clean()
	var store := PlayerStore.new(FILE)
	PlayerProfiles._store = store
	CosmeticProgress._persistent = false
	CosmeticProgress._data = Stats.normalize(null)
	NetworkManager._identity = PlayerIdentity.new("") # keinen Schlüssel anlegen
	NetworkManager.mode = NetworkManager.Mode.HOST
	NetworkManager.set("_joined", true)
	NetworkManager.players.clear()
	for id: int in [ME, OTHER]:
		NetworkManager.players[id] = { "name": "Spieler %d" % id, "color": id, "ready": false, "order": id, "cosmetics": {} }
	NetworkManager._uids[ME] = A
	NetworkManager._uids[OTHER] = B
	store.join(A, "Spieler 1")
	store.join(B, "Spieler 2")
	GameManager.round_seed = 4242
	var played := 0
	while BattlePass.tier_for_xp(store.get_progress(A)["pass"]["xp"]) < 1 and played < 30:
		played += 1
		_server_round(played, [ME, OTHER])
	_check(played > 1 and played < 15, "Stufe 1 nach %d Runden" % played)
	_check(CosmeticProgress.get_pass()["tier"] == 1, "Stufe kommt beim Client nicht an")
	_check(CosmeticProgress.get_pass()["coins"] == 50, "Münzen kommen beim Client nicht an")
	_check(CosmeticProgress._banner != null and CosmeticProgress._banner.playing, "kein Hinweis nach der Runde")
	# Spielzeit: eine echte Runde zwischen PLAYING und ROUND_RESULTS wird gemessen
	var before: int = store.get_progress(B)["pass"]["xp"]
	GameManager.phase = GameManager.Phase.PLAYING
	GameManager.state_changed.emit()
	# Runde läuft seit gut einer Sekunde: eine angefangene Minute (ohne zu warten, sonst schaltet der
	# GameManager selbst weiter)
	PlayerProfiles._round_started = maxi(Time.get_ticks_msec() - 1200, 0)
	GameManager.round_index = 99
	GameManager.round_results = [_result(OTHER, 1, 0), _result(ME, 2, 0)]
	GameManager.phase = GameManager.Phase.ROUND_RESULTS
	GameManager.state_changed.emit()
	_check(store.get_progress(B)["pass"]["xp"] - before == BattlePass.round_xp(0, true, 1.2),
			"Spielzeit nicht gezählt: %d" % (store.get_progress(B)["pass"]["xp"] - before))
	# Gast ohne UID bekommt nichts und wird nicht gespeichert
	NetworkManager._uids.erase(OTHER)
	_server_round(100, [OTHER, ME])
	_check(store.get_uids().size() == 2, "Gast gespeichert")
	NetworkManager._uids.clear()
	NetworkManager.players.clear()


func _server_round(number: int, order: Array) -> void:
	GameManager.phase = GameManager.Phase.PLAYING
	GameManager.state_changed.emit()
	GameManager.round_index = number
	GameManager.minigame_id = "flieger"
	GameManager.round_results = order.map(func(id: int) -> Dictionary:
		return _result(id, order.find(id) + 1, 10 - 3 * order.find(id)))
	GameManager.phase = GameManager.Phase.ROUND_RESULTS
	GameManager.state_changed.emit()


## Hinweis nach der Runde: wächst, feiert die Stufe, nimmt Nachgereichtes mit und verschwindet.
func _test_banner() -> void:
	Engine.time_scale = 4.0
	var banner := CosmeticProgress._banner
	await _until(func() -> bool: return not banner.playing)
	banner.last_tier = 0
	var goal := BattlePass.xp_for_tier(4)
	banner.show_gain(goal - 20, goal - 5)
	banner.show_gain(goal - 5, goal + 12)
	_check(banner.visible and banner.playing, "Hinweis nicht zu sehen")
	await _until(func() -> bool: return banner.last_tier == 4)
	_check(banner._title.text == "Stufe 4 erreicht!", "Text der Stufe: " + banner._title.text)
	await _until(func() -> bool: return not banner.playing)
	_check(int(banner._shown) == goal + 12 and not banner.visible, "Hinweis endet bei %f" % banner._shown)
	banner.show_gain(50, 50)
	_check(not banner.playing, "Hinweis ohne neue EP")
	# Beim Beitreten (Lobby, keine neue Stufe) kein Hinweis
	GameManager.phase = GameManager.Phase.LOBBY
	CosmeticProgress._show_gain(0, 50, false)
	_check(not banner.playing, "Hinweis beim Beitreten")
	Engine.time_scale = 1.0


## Fenster: Seiten rollen weich, Leiste unter den Karten, passt in 1280x720; neue Stufen werden
## der Reihe nach per Klick abgeholt, erst dann zählen Stück und Münzen; ESC schließt.
func _test_panel() -> void:
	get_window().size = Vector2i(1280, 720)
	Engine.time_scale = 4.0
	var data := Stats.normalize(null)
	BattlePass.add_xp(data, BattlePass.xp_for_tier(12) + 30)
	BattlePass.advance(data)
	CosmeticProgress._data = data
	CosmeticProgress._pass_claimed = 12
	CosmeticProgress._pass_owned.clear()
	var panel := BattlePassPanel.new()
	add_child(panel)
	await _until(func() -> bool: return not panel._playing)
	_check(panel._cards.size() == BattlePass.TIERS and panel._page == 1, "Seite mit Stufe 13 nicht offen")
	_check(panel._tier_label.text == "Stufe 12 von 40", "Stufe falsch: " + panel._tier_label.text)
	_check(panel._bar_label.text.begins_with("30 / %d EP bis Stufe 13" % BattlePass.tier_cost(13)), "Fortschritt: " + panel._bar_label.text)
	var track: BattlePassPanel.Track = panel._track
	_check(absf(track.value - (12 + 30.0 / BattlePass.tier_cost(13))) < 0.01, "Leiste steht bei %f" % track.value)
	_check(absf(panel._cards[13].get_global_rect().get_center().x - track.global_position.x - track.mark_x(13)) < 1.0,
			"Marke nicht unter der Karte")
	var box: Control = panel.get_child(1)
	_check(Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size).encloses(box.get_global_rect()),
			"Fenster passt nicht in 1280x720: %s" % box.get_global_rect())
	# Blättern: rollt, statt zu springen
	var before: float = panel._strip.position.x
	panel._next.pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	_check(panel._strip.position.x > -2 * BattlePassPanel.PAGE_STEP and panel._page == 2, "Seite springt")
	await _until(func() -> bool: return is_equal_approx(panel._strip.position.x, before - BattlePassPanel.PAGE_STEP))
	for i in 10:
		panel._next.pressed.emit()
	_check(panel._page == BattlePassPanel.PAGES - 1 and panel._next.disabled and not panel._back.disabled, "letzte Seite falsch")
	for i in 10:
		panel._back.pressed.emit()
	_check(panel._page == 0 and panel._back.disabled, "erste Seite falsch")
	# Drei neue Stufen vom Server: 13 Münzen, 14 Anzug, 15 Münzen
	var coins := CosmeticProgress.get_claimed_coins()
	var suit := BattlePass.reward_cosmetic(14)
	var state: Dictionary = data.duplicate(true)
	BattlePass.add_xp(state, BattlePass.xp_for_tier(15) + 10 - state["pass"]["xp"])
	var fresh := BattlePass.advance(state).map(func(t: int) -> String: return BattlePass.FRESH_PREFIX + str(t))
	CosmeticProgress.apply_server_state(state, fresh, false, false)
	_check(str(CosmeticProgress.unclaimed_tiers()) == str([13, 14, 15]), "wartende Stufen: %s" % [CosmeticProgress.unclaimed_tiers()])
	_check(CosmeticProgress.get_claimed_coins() == coins, "Münzen zählen vor dem Abholen")
	_check(not CosmeticProgress.is_unlocked(suit), "Stück vor dem Abholen frei")
	await _until(func() -> bool: return panel._reveal.showing and not panel._reveal._click.disabled)
	_check(track.value == 13.0 and panel._page == 1, "Leiste nicht an der Marke 13: %f" % track.value)
	panel._reveal._click.pressed.emit()
	await _until(func() -> bool: return CosmeticProgress.unclaimed_tiers().size() == 2)
	_check(CosmeticProgress.get_claimed_coins() == coins + BattlePass.reward_coins(13), "Münzen nach dem Abholen falsch")
	await _until(func() -> bool: return panel._reveal.showing and not panel._reveal._click.disabled)
	panel._reveal._all.pressed.emit()
	await _until(func() -> bool: return CosmeticProgress.unclaimed_tiers().is_empty())
	_check(CosmeticProgress.is_unlocked(suit), "Stück nach dem Abholen nicht frei")
	_check(CosmeticProgress.get_claimed_coins() == state["pass"]["coins"], "nicht alle Münzen abgeholt")
	await _until(func() -> bool: return not panel._playing)
	_check(panel._tier_label.text == "Stufe 15 von 40" and track.value > 15.0, "Ende des Abholens: " + panel._tier_label.text)
	_check(CosmeticProgress.get_pass_bar_xp() == state["pass"]["xp"], "Stand der Leiste nicht gemerkt")
	# Bonusstufen: kein Stück, Leiste bleibt voll. ESC mitten im Abholen: Rest wartet weiter
	state = state.duplicate(true)
	BattlePass.add_xp(state, BattlePass.xp_for_tier(BattlePass.TIERS + 1) - state["pass"]["xp"])
	BattlePass.advance(state)
	CosmeticProgress._pass_claimed = BattlePass.TIERS
	CosmeticProgress.apply_server_state(state, [BattlePass.FRESH_PREFIX + "41"], false, false)
	await _until(func() -> bool: return panel._reveal.showing)
	_check(panel._tier_label.text.begins_with("Stufe 40 erreicht"), "Ende des Passes: " + panel._tier_label.text)
	var esc := InputEventAction.new()
	esc.action = "ui_cancel"
	esc.pressed = true
	Input.parse_input_event(esc)
	await get_tree().process_frame
	await get_tree().process_frame
	_check(not is_instance_valid(panel) or panel.is_queued_for_deletion(), "ESC schließt nicht")
	_check(str(CosmeticProgress.unclaimed_tiers()) == str([41]), "Abbrechen holt ab")
	# Neuer Rechner: Altes wird nicht noch einmal gefeiert
	CosmeticProgress._pass_claimed = -1
	CosmeticProgress.apply_server_state(state, [], false, false)
	_check(CosmeticProgress.unclaimed_tiers().is_empty(), "neuer Rechner feiert alte Stufen")
	Engine.time_scale = 1.0


## Wartet, bis die Bedingung stimmt (höchstens 20 s).
func _until(done: Callable) -> void:
	var end := Time.get_ticks_msec() + 20000
	while not done.call():
		if Time.get_ticks_msec() > end:
			_check(false, "Zeit abgelaufen: " + str(get_stack()[1] if get_stack().size() > 1 else ""))
			return
		await get_tree().process_frame
