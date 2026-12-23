extends Node
## Test des Emotes „Jonglieren“ (als Szene, weil das Spiel die Autoloads braucht):
##   godot --headless --path . res://tools/emote_jonglieren_test.tscn
## Prüft Seltenheit und Bezug nur über den Battle Pass (auch nachträglich bei schon erreichter Stufe, die
## Münzen der Stufe bleiben), das Abholen samt Emote-Rad, die drei Bälle (hervorholen, Wurfbögen von Hand
## zu Hand, endlos bis zum Abbruch, danach alle weg), Abbrechen über den Server, Mitspieler und das
## Vorschaubild. Über das echte Netz prüft das tools/emote_jonglieren_lauf.sh. Gleiche Fälle für den
## Konto-Dienst in account_service/tests/test_emotes.py. Endet mit 0 (alles gut) oder 1.

const CosmeticStats := preload("res://core/cosmetics/cosmetic_stats.gd")
const EmoteRegistry := preload("res://core/emotes/emote_registry.gd")
const Emote := preload("res://core/emotes/emote.gd")
const EmoteJuggle := preload("res://core/emotes/emote_juggle.gd")
const BattlePass := preload("res://core/battle_pass/battle_pass.gd")
const BattlePassPanel := preload("res://ui/battle_pass_panel.gd")
const BattlePassReveal := preload("res://ui/battle_pass_reveal.gd")
const CharacterScene := preload("res://core/character/character.tscn")
const ID := "jonglieren"
const TIER := 21

var _failed := 0
var _checks := 0
var _emote: Emote


func _ready() -> void:
	CosmeticProgress._persistent = false
	_emote = EmoteRegistry.get_emote(ID)
	_check(_emote != null, "Emote fehlt")
	if _emote:
		_test_source()
		_test_late()
		_test_claim()
		_test_path()
		await _test_figure()
		await _test_other_players()
		await _test_cancel()
		_test_thumb()
		await _test_pass_window()
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


## Selten, nur im Battle Pass, auf einer Stufe, deren Münzen es weiter gibt.
func _test_source() -> void:
	_check(_emote.rarity == "rare" and _emote.rarity_name() == "Selten", "nicht selten")
	_check(_emote.source == "pass" and _emote.unlock_type == "pass" and _emote.unlock_count == TIER and _emote.price == 0,
			"nicht nur im Battle Pass")
	_check(BattlePass.tier_of(ID) == TIER and BattlePass.reward_cosmetic(TIER) == _emote, "Stufe %d vergibt es nicht" % TIER)
	_check(BattlePass.reward_coins(TIER) == 125, "Münzen der Stufe %d verschwunden" % TIER)
	_check(BattlePass.reward_text(TIER) == "Emote Jonglieren und 125 Mongo-Münzen", "Text: " + BattlePass.reward_text(TIER))
	# Weder von Anfang an noch durch Erfolge
	var data := CosmeticStats.start_progress()
	_check(not CosmeticStats.is_unlocked(_emote, data), "von Anfang an frei")
	for key in CosmeticStats.COUNTS:
		data["counts"][key] = CosmeticStats.MAX_COUNT
	for i in 100:
		data["minigame_wins"]["m%d" % i] = 50
	data["pass"]["tier"] = TIER - 1
	CosmeticStats.collect_unlocks(data)
	_check(not data["unlocked"].has(ID), "ohne die Stufe frei")
	# Aufstieg: Stück und Münzen
	data = CosmeticStats.start_progress()
	BattlePass.add_xp(data, BattlePass.xp_for_tier(TIER - 1))
	BattlePass.advance(data)
	_check(not CosmeticStats.is_unlocked(_emote, data), "eine Stufe zu früh")
	var coins: int = data["pass"]["coins"]
	BattlePass.add_xp(data, BattlePass.tier_cost(TIER))
	_check(BattlePass.advance(data) == [TIER], "Stufe nicht erreicht")
	_check(data["unlocked"].count(ID) == 1 and data["pass"]["coins"] == coins + 125, "Stufe vergibt Emote oder Münzen nicht")


## Stufe schon vor dem Update erreicht (Münzen bekommen, Emote noch unbekannt): kommt nach, Münzen bleiben.
func _test_late() -> void:
	for tier: int in [TIER, BattlePass.TIERS, BattlePass.TIERS + 3]:
		for version in range(1, CosmeticStats.VERSION + 1):
			var data := CosmeticStats.normalize({ "version": version, "unlocked": ["winken"],
					"pass": { "xp": BattlePass.xp_for_tier(tier), "tier": tier, "coins": 777, "earned": 777 } })
			_check(BattlePass.advance(data).is_empty(), "Stufe %d noch einmal vergeben" % tier)
			_check(CosmeticStats.collect_unlocks(data).has(_emote), "Stufe %d, Version %d: nicht nachgereicht" % [tier, version])
			_check(data["pass"]["coins"] == 777, "Münzen verändert")
			_check(CosmeticStats.normalize(JSON.parse_string(JSON.stringify(data)))["unlocked"].has(ID), "geht beim Speichern verloren")
	# Im Spiel: gleich nutzbar, ohne die alte Stufe noch einmal abzuholen
	var state := CosmeticStats.start_progress()
	state["pass"] = { "xp": BattlePass.xp_for_tier(30), "tier": 30, "coins": 5, "earned": 5 }
	CosmeticStats.collect_unlocks(state)
	CosmeticProgress._data = CosmeticStats.start_progress()
	CosmeticProgress._pass_claimed = 30
	CosmeticProgress._pass_owned.clear()
	CosmeticProgress.apply_server_state(state, [], false)
	_check(CosmeticProgress.is_unlocked(_emote) and CosmeticProgress.unclaimed_tiers().is_empty(), "nachgereicht, aber gesperrt")
	_check(CosmeticProgress.get_emote_wheel().has(ID), "nachgereicht, aber nicht auf dem Rad")


## Neue Stufe: bis zum Abholen gesperrt und nicht auf dem Rad, danach auf dem ersten freien Platz.
func _test_claim() -> void:
	var state := CosmeticStats.start_progress()
	BattlePass.add_xp(state, BattlePass.xp_for_tier(TIER - 1))
	BattlePass.advance(state)
	state["emote_wheel"] = ["winken", "", "tanzen"]
	CosmeticProgress._pass_claimed = TIER - 1
	CosmeticProgress.apply_server_state(state, [], false)
	var coins := CosmeticProgress.get_claimed_coins()
	var next: Dictionary = state.duplicate(true)
	BattlePass.add_xp(next, BattlePass.tier_cost(TIER))
	BattlePass.advance(next)
	next["emote_wheel"] = ["winken", ID, "tanzen"] # so legt es der Konto-Dienst ab
	CosmeticProgress.apply_server_state(next, [BattlePass.FRESH_PREFIX + str(TIER)], false)
	_check(CosmeticProgress.is_unclaimed(_emote) and not CosmeticProgress.is_unlocked(_emote), "vor dem Abholen frei")
	_check(CosmeticProgress.get_emote_wheel()[1] == "", "vor dem Abholen auf dem Rad")
	_check(CosmeticProgress.get_claimed_coins() == coins, "Münzen vor dem Abholen gezählt")
	CosmeticProgress.set_emote_wheel(["winken", "", "lachen"]) # Rad vor dem Abholen umgebaut
	CosmeticProgress.claim_tier(TIER)
	_check(CosmeticProgress.is_unlocked(_emote) and CosmeticProgress.get_emote_wheel()[1] == ID, "nach dem Abholen nicht auf dem Rad")
	_check(CosmeticProgress.get_claimed_coins() == coins + 125, "Münzen nach dem Abholen falsch")
	# Schon vorhanden (z. B. vom Admin geschenkt): Ersatz zusätzlich zu den Münzen der Stufe
	state["unlocked"].append(ID)
	CosmeticProgress._data = CosmeticStats.normalize(state)
	CosmeticProgress._pass_claimed = TIER - 1
	BattlePass.add_xp(state, BattlePass.tier_cost(TIER))
	BattlePass.advance(state)
	CosmeticProgress.apply_server_state(state, [BattlePass.FRESH_PREFIX + str(TIER)], false)
	_check(CosmeticProgress.tier_coins(TIER) == 125 + BattlePass.OWNED_COINS and CosmeticProgress.is_unlocked(_emote)
			and CosmeticProgress.get_claimed_coins() == coins, "schon vorhanden: Münzen falsch")
	CosmeticProgress._data = CosmeticStats.start_progress()
	CosmeticProgress._pass_claimed = -1
	CosmeticProgress._pass_owned.clear()


## Bahn der Bälle: stetig, nie ineinander, über den Händen, jeder Ball fliegt in die andere Hand.
func _test_path() -> void:
	var loop := _emote.duration - _emote.loop_from
	_check(_emote.is_endless() and is_equal_approx(loop, 6.0 * EmoteJuggle.BEAT), "Schleife ist nicht sechs Würfe lang")
	# Die Schleife schließt nahtlos: Nach jedem Durchgang liegen Bälle und Arme wieder gleich, auch nach langer Zeit
	for i in 36:
		var at := _emote.loop_from + loop * (i + 0.5) / 36.0
		for ball in 3:
			for later: float in [at + loop, at + 1000.0 * loop]:
				_check(EmoteJuggle.ball_at(_emote, ball, at).distance_to(EmoteJuggle.ball_at(_emote, ball, later)) < 0.01,
						"Ball %d liegt bei %.2f s anders als im ersten Durchgang" % [ball, later])
	var step := 1.0 / 120.0
	var before: Array[Vector3] = []
	var closest := INF
	var fastest := 0.0
	var top := 0.0
	var t := 0.0
	while t < _emote.duration + 2.0 * loop:
		var now: Array[Vector3] = []
		var flying := 0
		for ball in 3:
			now.append(EmoteJuggle.ball_at(_emote, ball, t))
			flying += 1 if EmoteJuggle.is_flying(ball, t) else 0
			if not before.is_empty():
				fastest = maxf(fastest, now[ball].distance_to(before[ball]) / step)
			if EmoteJuggle.is_flying(ball, t):
				top = maxf(top, now[ball].y)
				_check(now[ball].z < -0.24 - EmoteJuggle.RADIUS, "Ball %d fliegt bei %.2f s durch den Kopf" % [ball, t])
		if EmoteJuggle.size_at(t) >= 1.0:
			for pair: Array in [[0, 1], [0, 2], [1, 2]]:
				var gap: float = now[pair[0]].distance_to(now[pair[1]])
				if gap < closest:
					closest = gap
		if t > EmoteJuggle.throw_time(1) + 0.05:
			_check(flying >= 1, "bei %.2f s kein Ball in der Luft" % t)
		before = now
		t += step
	_check(closest > EmoteJuggle.RADIUS * 1.9, "Bälle stecken ineinander: %.3f m" % closest)
	_check(fastest < 9.0, "Ball springt: %.1f m/s" % fastest)
	_check(top > 2.0, "Würfe zu flach: %.2f m" % top)
	for k in 12:
		var ball := k % 3
		var from := EmoteJuggle.ball_at(_emote, ball, EmoteJuggle.throw_time(k) + 0.001)
		var to := EmoteJuggle.ball_at(_emote, ball, EmoteJuggle.catch_time(k) - 0.001)
		_check(signf(from.x) == (1.0 if k % 2 == 0 else -1.0) and signf(to.x) == -signf(from.x), "Wurf %d nicht von Hand zu Hand" % k)


## An der Figur: drei Farben, erst nach dem Hervorholen da, in der Hand wirklich an der Hand, endlos, nach
## dem Abbruch weg.
func _test_figure() -> void:
	var figure: Character = CharacterScene.instantiate()
	add_child(figure)
	await _frames(1)
	figure.rotation.y = 0.8
	figure.play_emote(_emote)
	await _frames(1)
	var effect: Variant = figure._emote_effect
	var juggle: EmoteJuggle = effect._juggle
	_check(juggle != null and is_instance_valid(juggle.balls) and juggle.balls.get_child_count() == 3, "keine drei Bälle")
	if juggle == null:
		return
	_check(not effect.emitting, "Teilchen statt Bällen")
	var colors: Array[Color] = []
	for ball: MeshInstance3D in juggle.balls.get_children():
		colors.append((ball.material_override as StandardMaterial3D).albedo_color)
	for pair: Array in [[0, 1], [0, 2], [1, 2]]:
		var a := colors[pair[0]]
		var b := colors[pair[1]]
		_check(Vector3(a.r - b.r, a.g - b.g, a.b - b.b).length() > 0.6, "Farben zu ähnlich")
	# In Echtschritten durchspielen: Arme blenden weich nach, Bälle in der Hand bleiben trotzdem dran
	var worst := 0.0
	var seen := 0
	figure.play_emote(_emote)
	effect = figure._emote_effect
	juggle = effect._juggle
	figure.set_process(false)
	effect.set_process(false)
	for i in 1200: # 20 s, also mehr als zehn Durchgänge
		var t := (i + 1) / 60.0
		figure._process(1.0 / 60.0)
		effect._process(1.0 / 60.0)
		var shown := _shown_balls(juggle)
		if t < EmoteJuggle.OUT_FROM:
			_check(shown == 0, "Bälle bei %.2f s zu sehen" % t)
		elif t > EmoteJuggle.OUT_TO + 0.05:
			_check(shown == 3, "bei %.2f s nur %d Bälle" % [t, shown])
			for ball in 3:
				if EmoteJuggle.is_flying(ball, t - EmoteJuggle.ARM_LAG):
					continue
				seen += 1
				var at: Vector3 = (juggle.balls.get_child(ball) as Node3D).global_position
				worst = maxf(worst, minf(_palm_distance(figure._arm_l, at), _palm_distance(figure._arm_r, at)))
	_check(seen > 100 and worst < 0.05, "Ball neben der Hand: %.3f m" % worst)
	_check(figure.is_emoting(), "hört von selbst auf")
	_check(figure._emote_label == null, "Ruf bleibt für immer stehen")
	var root := juggle.balls
	figure.stop_emote()
	await _frames(2)
	_check(not figure.is_emoting() and not is_instance_valid(root), "Bälle bleiben nach dem Abbruch")
	# Abbruch mitten im Wurf, dann ein anderes Emote darüber
	figure.set_process(true)
	for next: Emote in [null, EmoteRegistry.get_emote("winken")]:
		figure.play_emote(_emote)
		root = figure._emote_effect._juggle.balls
		figure._emote_effect._process(1.5)
		_check(_shown_balls(figure._emote_effect._juggle) == 3, "Bälle fehlen vor dem Abbruch")
		if next:
			figure.play_emote(next)
		else:
			figure.stop_emote()
		await _frames(2)
		_check(not is_instance_valid(root) and figure.find_children("Jonglierbaelle*", "", true, false).is_empty(),
				"Bälle bleiben nach dem Abbruch")
	# Beide Hände voll (z. B. Kartoffel): keine Bälle, die durch den Gegenstand fliegen
	figure.play_emote(_emote)
	figure.holds_item = true
	figure._emote_effect._process(1.5)
	_check(not figure._emote_effect._juggle.balls.visible, "Bälle trotz voller Hände")
	figure.queue_free()
	await _frames(1)


func _shown_balls(juggle: EmoteJuggle) -> int:
	return juggle.balls.get_children().filter(func(b: Node3D) -> bool: return b.is_visible_in_tree() and b.scale.x > 0.02).size()


## Abstand eines Punkts zur Handfläche (vorderer oder hinterer Platz, dazwischen beim Rutschen).
func _palm_distance(arm: Node3D, point: Vector3) -> float:
	var front := arm.global_transform * EmoteJuggle.PALM
	var back := arm.global_transform * (EmoteJuggle.PALM + EmoteJuggle.SLOT)
	return point.distance_to(Geometry3D.get_closest_point_to_segment(point, front, back))


## Mitspieler: Die Meldung aus dem Netz (nur Spieler und Kennung) reicht, die Bälle fliegen überall gleich,
## und nur bei der Figur, die gemeint ist.
func _test_other_players() -> void:
	var figures: Array[Character] = []
	for peer: int in [7, 7, 8]: # Spieler 7 auf zwei Rechnern, dazu ein anderer
		var figure: Character = CharacterScene.instantiate()
		add_child(figure)
		figure.follow_emotes(peer)
		figures.append(figure)
	await _frames(1)
	NetworkManager.emote_played.emit(7, ID)
	_check(figures[0].is_emoting() and figures[1].is_emoting() and not figures[2].is_emoting(), "falsche Figur jongliert")
	for i in 2:
		figures[i]._emote_effect._process(2.0)
	for ball in 3:
		_check(figures[0]._emote_effect._juggle.balls.get_child(ball).position
				== figures[1]._emote_effect._juggle.balls.get_child(ball).position, "Bälle nicht überall gleich")
	for figure in figures:
		figure.queue_free()
	await _frames(1)


## Abbrechen über den Server (hier Host): dieselbe Auswahl noch einmal, ein anderes Emote, Rundenbeginn.
func _test_cancel() -> void:
	NetworkManager.mode = NetworkManager.Mode.HOST
	NetworkManager.set("_joined", true)
	NetworkManager.players[1] = { "name": "S1", "color": 0, "ready": false, "order": 0, "cosmetics": {} }
	PlayerProfiles.set_account_info(1, { "unlocked": [ID] })
	GameManager.phase = GameManager.Phase.LOBBY
	var figure: Character = CharacterScene.instantiate()
	add_child(figure)
	figure.setup_for_player(1)
	_request(ID)
	_check(figure.is_emoting() and NetworkManager.get_endless_emote(1) == ID, "jongliert nicht")
	# Neu aufgebaute Figur desselben Spielers macht weiter, eine fremde nicht
	var again: Character = CharacterScene.instantiate()
	add_child(again)
	again.follow_emotes(1)
	_check(again.is_emoting(), "neue Figur jongliert nicht weiter")
	again.follow_emotes(2)
	_check(not again.is_emoting(), "Figur jongliert für einen anderen Spieler weiter")
	again.queue_free()
	# Dieselbe Auswahl hört sofort auf, ohne Abklingzeit
	NetworkManager.request_emote(ID)
	await _frames(2)
	_check(not figure.is_emoting() and NetworkManager.get_endless_emote(1) == "" and _ball_nodes(figure) == 0, "Abbruch wirkt nicht")
	NetworkManager.request_emote("")
	_check(not figure.is_emoting(), "leere Kennung startet etwas")
	# Ein anderes Emote löst es ab
	_request(ID)
	_request("winken")
	await _frames(2)
	_check(figure._emote.id == "winken" and NetworkManager.get_endless_emote(1) == "" and _ball_nodes(figure) == 0, "Winken löst nicht ab")
	# Wo Emotes nicht erlaubt sind, beendet es der Server
	_request(ID)
	GameManager.phase = GameManager.Phase.INTRO
	await _frames(3)
	_check(not figure.is_emoting() and NetworkManager.get_endless_emote(1) == "" and not NetworkManager.is_processing(),
			"jongliert in die nächste Runde hinein")
	# Wer geht, ist raus
	GameManager.phase = GameManager.Phase.LOBBY
	_request(ID)
	NetworkManager.players.erase(1)
	await _frames(3)
	_check(NetworkManager.get_endless_emote(1) == "", "Emote eines Gegangenen läuft weiter")
	figure.queue_free()
	NetworkManager.set("_joined", false)
	NetworkManager.mode = NetworkManager.Mode.OFFLINE


func _request(id: String) -> void:
	NetworkManager._emote_times.clear()
	NetworkManager._own_emote_time = -100000
	NetworkManager.request_emote(id)


func _ball_nodes(figure: Node) -> int:
	return figure.find_children("Jonglierbaelle*", "", true, false).size()


## Vorschaubild in Spind, Shop-Rahmen und Battle Pass zeigt die Bälle in der Luft.
func _test_thumb() -> void:
	var t := _emote.thumb * _emote.duration
	var balls := EmoteJuggle.build_balls(_emote, t)
	_check(balls.get_children().all(func(b: Node3D) -> bool: return b.visible and is_equal_approx(b.scale.x, 1.0)), "Vorschau ohne Bälle")
	_check(range(3).any(func(b: int) -> bool: return EmoteJuggle.is_flying(b, t)), "Vorschau: kein Ball in der Luft")
	balls.free()


## Battle-Pass-Fenster: Karte zeigt Name, Seltenheit und Münzen, beim Abholen steht beides da.
func _test_pass_window() -> void:
	var panel := BattlePassPanel.new()
	add_child(panel)
	await _frames(3)
	var card: PanelContainer = panel._cards[TIER]
	var texts := card.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)
	_check(texts.has("Jonglieren") and texts.has("Selten +125 Münzen"), "Karte: %s" % [texts])
	_check(is_equal_approx(card.size.x, BattlePassPanel.CARD_SIZE.x), "Karte zu breit: %.0f" % card.size.x)
	panel.queue_free()
	for owned: int in [0, BattlePass.OWNED_COINS]:
		var reveal := BattlePassReveal.new()
		add_child(reveal)
		reveal.reveal("Stufe 21", _emote, 125 + owned, false, Rect2(0, 0, 140, 200), 125)
		texts = reveal._texts.get_children().map(func(l: Label) -> String: return l.text)
		_check(texts.has("Jonglieren") and texts.has("Dazu 125 Mongo-Münzen"), "Abholen: %s" % [texts])
		_check(texts.has("Hast du schon, dafür gibt es 50 Mongo-Münzen") == (owned > 0), "Abholen, schon vorhanden: %s" % [texts])
		reveal.queue_free()
	await _frames(1)
