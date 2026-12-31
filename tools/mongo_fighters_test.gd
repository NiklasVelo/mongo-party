extends Node
## Test von „Mongo Fighters“ ohne Netz (als Szene, weil das Minispiel die Autoloads braucht):
##   godot --headless --path . res://tools/mongo_fighters_test.tscn
## Prüft die Helden-Dateien (vollständig, verschieden), die Bewegung (Sprung, Doppelsprung, Ducken,
## Blocken, Wände, Abklingzeit), die Trefferboxen (Ducken unter dem Feuerball, Springen über das
## Erdbeben), die Turnierregeln (Paarungen, Freilos, Zeitlimit, Gleichstand) und spielt im
## Host-Modus ganze Turniere mit 2 bis 12 Spielern durch: Kämpfe per K.o. und per Zeitablauf,
## Freilos bei ungerader Zahl, Zuschauer auf der Bank, Platzierung nach Runde des Ausscheidens,
## Blocken, Angriffe, die der Server ablehnt, ein Spieler, der mitten im Kampf geht, und dass
## Dauerklicken auf den leichten Angriff keine Endloskombo ergibt (Kombo-Grenze) und Wiesel beim
## Schaden pro Sekunde nicht herausragt. Dazu: Tipps der Bank,
## Trefferpause nur im Bild, Haltungen ohne Sprünge, Schlussbild vor der Tafel, Zeitlimit reicht.
## Endet mit 0 (alles gut) oder 1.

const MinigameRegistry := preload("res://core/minigame_registry.gd")
const HeroRegistry := preload("res://minigames/mongo_fighters/hero_registry.gd")
const FighterHero := preload("res://minigames/mongo_fighters/fighter_hero.gd")
const FighterMove := preload("res://minigames/mongo_fighters/fighter_move.gd")
const FighterSim := preload("res://minigames/mongo_fighters/fighter_sim.gd")
const FighterView := preload("res://minigames/mongo_fighters/fighter_view.gd")
const FightRules := preload("res://minigames/mongo_fighters/fight_rules.gd")
const Arena := preload("res://minigames/mongo_fighters/arena.gd")
const BenchTips := preload("res://minigames/mongo_fighters/bench_tips.gd")
const FighterFx := preload("res://minigames/mongo_fighters/fighter_fx.gd")

const DT := 1.0 / 60.0

var _failed := 0
var _checks := 0
var _ids: Array[int] = []


func _ready() -> void:
	_test_heroes()
	_test_movement()
	_test_hitboxes()
	_test_rules()
	_test_no_endless_combo()
	_test_weasel_balance()
	# Host ohne Netzwerk: Anfragen und Eingaben landen direkt beim „Server“
	NetworkManager.mode = NetworkManager.Mode.HOST
	NetworkManager._joined = true
	var main := Node.new()
	main.name = "Main"
	var world := Node3D.new()
	world.name = "World"
	main.add_child(world)
	get_tree().root.add_child.call_deferred(main)
	await _frames(2)
	GameManager.set_process(false) # die Phasen schaltet der Test weiter
	for count in range(2, 13):
		await _test_tournament(count)
	await _test_server_checks()
	await _test_player_leaves()
	await _test_tips()
	await _test_bench()
	await _test_hold()
	_test_tip_count()
	_test_poses()
	_test_duration()
	_test_fight_hint()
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


# --- Helden ---------------------------------------------------------------------------

func _test_heroes() -> void:
	var heroes := HeroRegistry.all()
	_check(heroes.size() >= 4, "nur %d Helden" % heroes.size())
	var looks := {}
	var kinds := {}
	for hero: FighterHero in heroes:
		_check(hero.problems() == "", "%s: %s" % [hero.id, hero.problems()])
		_check(hero.description.length() <= 160, "%s: Beschreibung zu lang" % hero.id)
		_check(not hero.parts.is_empty(), "%s: keine Zierteile" % hero.id)
		_check(hero.special.title != "", "%s: Spezialangriff ohne Namen" % hero.id)
		looks["%s|%d|%s" % [hero.body_scale, hero.parts.size(), hero.accent.to_html()]] = true
		kinds[hero.special.kind] = true
		for key in ["light", "heavy", "special"]:
			var move := hero.move(key)
			_check(move.total() < 1.5 and move.damage <= 25.0, "%s/%s: zu langsam oder zu stark" % [hero.id, key])
		_check(hero.light.total() < hero.heavy.total() and hero.light.damage < hero.heavy.damage,
				"%s: leichter Angriff nicht schneller und schwächer als der schwere" % hero.id)
	_check(looks.size() == heroes.size(), "zwei Helden sehen gleich aus")
	_check(kinds.size() >= 3, "Spezialangriffe zu ähnlich (%d Arten)" % kinds.size())
	# Unterschiedlicher Spielstil: Leben, Tempo und Sprung streuen
	var hp := heroes.map(func(h: FighterHero) -> float: return h.max_hp)
	var speed := heroes.map(func(h: FighterHero) -> float: return h.walk_speed)
	_check(hp.max() - hp.min() >= 30.0 and speed.max() - speed.min() >= 1.5, "Helden spielen sich zu ähnlich")
	_check(heroes.any(func(h: FighterHero) -> bool: return h.air_jumps > 0), "niemand hat einen Doppelsprung")
	_check(HeroRegistry.has("funkel") and not HeroRegistry.has("gibtsnicht") and not HeroRegistry.has(5), "HeroRegistry.has")


# --- Bewegung -------------------------------------------------------------------------

func _in(x := 0.0, jump := false, crouch := false, block := false, attack := "") -> Dictionary:
	return { "x": x, "jump": jump, "crouch": crouch, "block": block, "attack": attack }


func _sim(id: String) -> FighterSim:
	var sim := FighterSim.new(HeroRegistry.get_hero(id))
	sim.reset(0.0, 1)
	sim.frozen = false
	return sim


func _test_movement() -> void:
	var sim := _sim("ruediger")
	sim.tick(DT, _in(0.0, true), null)
	var top := 0.0
	for i in 120:
		sim.tick(DT, _in(), null)
		top = maxf(top, sim.pos.y)
	_check(top > 1.2 and sim.on_ground and sim.pos.y == 0.0, "Sprung: %.2f m hoch, wieder am Boden" % top)
	# Doppelsprung nur beim Wiesel
	for id in ["wiesel", "ruediger"]:
		var s := _sim(id)
		s.tick(DT, _in(0.0, true), null)
		for i in 20:
			s.tick(DT, _in(), null)
		var vy := s.vel.y
		s.tick(DT, _in(0.0, true), null)
		_check((s.vel.y > vy + 3.0) == (id == "wiesel"), "%s: Doppelsprung %s" % [id, "fehlt" if id == "wiesel" else "geht"])
	# Laufen, Wände
	sim = _sim("wiesel")
	for i in 300:
		sim.tick(DT, _in(1.0), null)
	_check(sim.pos.x < FighterSim.HALF_WIDTH and sim.pos.x > FighterSim.HALF_WIDTH - 0.6, "läuft durch die Wand: %.2f" % sim.pos.x)
	# Blocken und Ducken: stehen bleiben
	for mode in ["block", "crouch"]:
		sim = _sim("ruediger")
		for i in 30:
			sim.tick(DT, _in(1.0, false, mode == "crouch", mode == "block"), null)
		_check(absf(sim.pos.x) < 0.01, "%s: bewegt sich (%.2f)" % [mode, sim.pos.x])
		_check(sim.flags() & (FighterSim.FLAG_BLOCK if mode == "block" else FighterSim.FLAG_CROUCH) != 0, mode + ": Flag fehlt")
	# Nicht durch den Gegner
	sim = _sim("ruediger")
	for i in 120:
		sim.tick(DT, _in(1.0), Vector2(2.0, 0.0))
	_check(sim.pos.x <= 2.0 - FighterSim.PUSH_GAP + 0.01, "läuft durch den Gegner: %.2f" % sim.pos.x)
	_check(sim.facing == 1, "schaut nicht zum Gegner")
	# Angriff: startet, blockiert weitere, Abklingzeit des Spezialangriffs
	sim = _sim("funkel")
	_check(sim.tick(DT, _in(0.0, false, false, false, "special"), null) == "special", "Spezial startet nicht")
	_check(sim.tick(DT, _in(0.0, false, false, false, "light"), null) == "", "Angriff mitten im Angriff")
	for i in 70:
		sim.tick(DT, _in(), null)
	_check(sim.tick(DT, _in(0.0, false, false, false, "special"), null) == "", "Spezial ohne Abklingzeit")
	_check(sim.tick(DT, _in(0.0, false, false, false, "light"), null) == "light", "leichter Angriff gesperrt")
	# Treffer: Rückstoß, benommen, Angriff abgebrochen
	sim = _sim("brummbaer")
	sim.tick(DT, _in(0.0, false, false, false, "heavy"), null)
	sim.apply_hit(Vector2(5, 3), 0.4, false)
	_check(sim.move_key == "" and sim.hitstun > 0.0 and sim.vel.x > 0.0 and sim.vel.x < 5.0, "Treffer wirkt nicht (Brummbär steckt weniger Rückstoß ein)")
	_check(sim.tick(DT, _in(0.0, false, false, false, "light"), null) == "", "greift benommen an")
	# Eingefroren (vor dem Start): keine Bewegung
	sim = _sim("wiesel")
	sim.frozen = true
	for i in 30:
		sim.tick(DT, _in(1.0, true), null)
	_check(sim.pos == Vector2.ZERO, "bewegt sich vor dem Start")


func _test_hitboxes() -> void:
	var funkel := HeroRegistry.get_hero("funkel")
	var fireball := funkel.special
	var bottom := fireball.projectile_height - fireball.projectile_size / 2.0
	for hero: FighterHero in HeroRegistry.all():
		var crouched := FighterSim.hurtbox(hero, Vector2.ZERO, true)
		var standing := FighterSim.hurtbox(hero, Vector2.ZERO, false)
		_check(standing.end.y > bottom, "%s: Feuerball fliegt im Stehen drüber" % hero.id)
		if hero.id != "brummbaer":
			_check(crouched.end.y < bottom, "%s: kann sich nicht unter dem Feuerball ducken" % hero.id)
	# Erdbeben: trifft am Boden, nicht im Sprung
	var bear := HeroRegistry.get_hero("brummbaer")
	var quake := FighterSim.hitbox(bear, bear.special, Vector2.ZERO, 1, false)
	var victim := HeroRegistry.get_hero("ruediger")
	_check(quake.intersects(FighterSim.hurtbox(victim, Vector2(-2.5, 0.0), false)), "Erdbeben trifft hinten am Boden nicht")
	_check(not quake.intersects(FighterSim.hurtbox(victim, Vector2(2.0, 1.0), false)), "Erdbeben trifft im Sprung")
	# Leichter Angriff trifft in Nahkampfweite, nicht über die halbe Arena
	var knight := HeroRegistry.get_hero("ruediger")
	var jab := FighterSim.hitbox(knight, knight.light, Vector2.ZERO, 1, false)
	_check(jab.intersects(FighterSim.hurtbox(victim, Vector2(1.0, 0.0), false)), "Schwertstich trifft nah nicht")
	_check(not jab.intersects(FighterSim.hurtbox(victim, Vector2(3.0, 0.0), false)), "Schwertstich trifft zu weit")
	_check(not jab.intersects(FighterSim.hurtbox(victim, Vector2(-1.0, 0.0), false)), "Schwertstich trifft hinten")
	# Blitzschritt: die Trefferbox wandert mit
	var weasel := HeroRegistry.get_hero("wiesel")
	var dash := weasel.special
	var start := FighterSim.move_origin(dash, Vector2.ZERO, Vector2.ZERO, 1, dash.startup)
	var end := FighterSim.move_origin(dash, Vector2.ZERO, Vector2.ZERO, 1, dash.startup + dash.active)
	_check(end.x - start.x > 3.0, "Blitzschritt kommt nicht voran (%.2f m)" % (end.x - start.x))


# --- Turnierregeln -------------------------------------------------------------------

func _test_rules() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for count in range(2, 13):
		var alive: Array = range(1, count + 1)
		var byes := {}
		var rounds := 0
		while alive.size() > 1:
			var pairing := FightRules.pair_up(alive, byes, rng)
			var seen: Array = []
			for pair: Array in pairing["pairs"]:
				seen.append_array(pair)
			var bye: int = pairing["bye"]
			if bye >= 0:
				seen.append(bye)
			seen.sort()
			_check(seen == alive, "%d Spieler: Paarung lässt jemanden aus oder doppelt" % count)
			_check((bye >= 0) == (alive.size() % 2 == 1), "%d Spieler: Freilos falsch" % count)
			if bye >= 0:
				# Nur wer bisher am wenigsten Freilose hatte
				var fewest: int = alive.map(func(id: int) -> int: return byes.get(id, 0)).min()
				_check(int(byes.get(bye, 0)) == fewest, "%d Spieler: Freilos zweimal, obwohl andere noch keins hatten" % count)
				byes[bye] = int(byes.get(bye, 0)) + 1
			var next: Array = []
			for pair: Array in pairing["pairs"]:
				next.append(pair[rng.randi_range(0, 1)])
			if bye >= 0:
				next.append(bye)
			next.sort()
			alive = next
			rounds += 1
		_check(rounds == FightRules.rounds_needed(count), "%d Spieler: %d statt %d Runden" % [count, rounds, FightRules.rounds_needed(count)])
	_check(FightRules.rounds_needed(12) == 4 and FightRules.rounds_needed(2) == 1 and FightRules.rounds_needed(5) == 3, "rounds_needed")
	_check(FightRules.fight_time(2, 12) == FightRules.FIGHT_TIME_FINAL and FightRules.fight_time(8, 8) == FightRules.FIGHT_TIME
			and FightRules.fight_time(12, 12) == FightRules.FIGHT_TIME_CROWD, "Zeitlimit")
	_check(Loc.german(FightRules.round_name(2, 3)) == "Finale" and Loc.german(FightRules.round_name(3, 2)) == "Halbfinale"
			and Loc.german(FightRules.round_name(7, 1)) == "Viertelfinale" and Loc.german(FightRules.round_name(12, 1)) == "Runde 1", "Rundennamen")
	# Zeit abgelaufen: Reihenfolge der Entscheidung
	var a := { "id": 1, "hp": 50.0, "max_hp": 100.0, "dealt": 10.0 }
	var b := { "id": 2, "hp": 60.0, "max_hp": 130.0, "dealt": 30.0 }
	_check(FightRules.timeout_winner(a, b, 2, false)[0] == 1, "Zeit: Anteil am Leben zählt nicht")
	b["hp"] = 65.0
	_check(FightRules.timeout_winner(a, b, 1, true)[0] == 2, "Zeit: Gleichstand nicht nach Schaden")
	b["dealt"] = 10.0
	_check(FightRules.timeout_winner(a, b, 2, true)[0] == 2, "Zeit: Gleichstand nicht nach letztem Treffer")
	_check(FightRules.timeout_winner(a, b, -1, true)[0] == 1 and FightRules.timeout_winner(a, b, -1, false)[0] == 2,
			"Zeit: Münzwurf")


# --- Kombo-Grenze ---------------------------------------------------------------------

## Dauerklick auf den leichten Angriff gegen einen Gegner, der nichts tut, im ungünstigsten Fall
## (jeder Schlag trifft erst am Ende seines Trefferfensters): Nach höchstens COMBO_MAX Treffern
## bricht der Getroffene aus und hat danach Zeit, wegzukommen, ohne getroffen zu werden.
func _test_no_endless_combo() -> void:
	for hero: FighterHero in HeroRegistry.all():
		var light := hero.light
		# Vorteil nach einem Treffer nicht größer als die Pause bis zum nächsten Schlag
		_check(light.hitstun <= light.startup + light.recovery + 0.001,
				"%s: Benommenheit (%.2f s) länger als die Pause bis zum nächsten leichten Schlag" % [hero.id, light.hitstun])
		var state := {}
		var start := 0.0
		var in_row := 0
		var longest := 0
		var breaks := 0
		var free_after_break := INF
		var broke_at := -1.0
		while start < 20.0:
			var at := start + light.startup + light.active - 0.001
			if FightRules.is_guarded(state, at):
				start += light.total()
				continue
			var gap := at - float(state.get("stun_end", -INF))
			in_row = in_row + 1 if gap <= FightRules.COMBO_GAP else 1
			longest = maxi(longest, in_row)
			if broke_at >= 0.0:
				free_after_break = minf(free_after_break, gap)
				broke_at = -1.0
			var result := FightRules.combo_hit(state, at, light.hitstun, false)
			if result["break"]:
				breaks += 1
				in_row = 0
				broke_at = at
			start += light.total()
		_check(longest <= FightRules.COMBO_MAX, "%s: %d leichte Treffer in Folge" % [hero.id, longest])
		# Wer verkettet, löst das Ausbrechen aus und lässt danach Zeit zum Entkommen
		_check(longest < 2 or breaks >= 1, "%s: Dauerklick löst nie ein Ausbrechen aus" % hero.id)
		_check(breaks == 0 or free_after_break >= 0.5, "%s: nach dem Ausbrechen nur %.2f s frei" % [hero.id, free_after_break])
	# Kurze Folgen bleiben unverändert, geblockte Treffer beenden die Kombo
	var seq := {}
	for i in FightRules.COMBO_MAX - 1:
		var result := FightRules.combo_hit(seq, i * 0.2, 0.3, false)
		_check(result["stun"] == 0.3 and not result["break"], "Kombo-Grenze greift schon beim %d. Treffer" % (i + 1))
	_check(not FightRules.combo_hit(seq, 0.65, 0.18, true)["break"], "geblockter Treffer löst Ausbrechen aus")
	_check(FightRules.combo_hit(seq, 0.8, 0.3, false)["combo"] == 1, "Block beendet die Kombo nicht")
	# Wer lange genug frei war, fängt bei 1 an
	_check(FightRules.combo_hit(seq, 5.0, 0.3, false)["combo"] == 1, "Kombo zählt über eine Pause hinweg weiter")


# --- Balance --------------------------------------------------------------------------

## Wiesel ist die Schnellste und springt doppelt, darf dafür beim Schaden pro Sekunde nicht über dem
## Schnitt der anderen liegen (leicht und schwer), aber auch nicht weit darunter.
func _test_weasel_balance() -> void:
	var weasel := HeroRegistry.get_hero("wiesel")
	var others := HeroRegistry.all().filter(func(h: FighterHero) -> bool: return h.id != "wiesel")
	for key: String in ["light", "heavy"]:
		var average := 0.0
		for hero: FighterHero in others:
			average += hero.move(key).damage / hero.move(key).total() / others.size()
		var own := weasel.move(key).damage / weasel.move(key).total()
		_check(own <= average, "Wiesel/%s: %.1f Schaden pro Sekunde, die anderen im Schnitt %.1f" % [key, own, average])
		_check(own >= average * 0.7, "Wiesel/%s: mit %.1f Schaden pro Sekunde zu schwach (Schnitt %.1f)" % [key, own, average])
	for hero: FighterHero in others:
		_check(weasel.walk_speed > hero.walk_speed and weasel.light.total() < hero.light.total(),
				"Wiesel ist nicht mehr schneller als %s" % hero.id)


# --- Ganzes Turnier im Host-Modus -----------------------------------------------------

func _players(count: int) -> void:
	NetworkManager.players.clear()
	_ids.clear()
	for id in range(1, count + 1):
		NetworkManager.players[id] = { "name": "Spieler %02d" % id, "color": id - 1, "ready": true, "order": id, "cosmetics": {} }
		_ids.append(id)


func _start_game(count: int) -> Minigame:
	_players(count)
	GameManager._scores.clear()
	GameManager.mode_settings = { "off": MinigameRegistry.all_infos().map(func(i: MinigameInfo) -> String: return i.id).filter(
			func(id: String) -> bool: return id != "mongo_fighters"), "chances": {} }
	GameManager.phase = GameManager.Phase.LOBBY
	GameManager._start_round()
	while GameManager.phase != GameManager.Phase.INTRO:
		GameManager._advance()
	GameManager._advance() # Countdown
	await _frames(2)
	GameManager._advance() # los
	await _frames(2)
	return GameManager.minigame


## Server-Zeit eines Schritts weiterschalten (Timer abgelaufen).
func _advance(game: Minigame) -> void:
	game._timer = 0.0
	game._server_process(0.0)


func _test_tournament(count: int) -> void:
	var what := "%d Spieler" % count
	var game := await _start_game(count)
	if game == null or game.info.id != "mongo_fighters":
		_check(false, what + ": lädt nicht")
		return
	_check(game._phase == game.Phase.SELECT, what + ": keine Heldenauswahl")
	_check(game._arenas.size() == ceili(count / 2.0), what + ": %d Arenen" % game._arenas.size())
	# Heldenauswahl: Spieler 1 wählt, die anderen nicht (sie behalten den Vorschlag)
	game._pick(3, true)
	_check(game._heroes[1] == (HeroRegistry.all()[3] as FighterHero).id and game._locked[1], what + ": Wahl kommt nicht an")
	_check((game._views[1] as FighterView).hero.id == game._heroes[1], what + ": Figur zeigt den Helden nicht")
	_advance(game)
	var lost_in := {} # Spieler -> Runde, in der er verloren hat
	var round_no := 0
	var guard := 0
	while game._phase != game.Phase.DONE and guard < 10:
		guard += 1
		round_no += 1
		_check(game._phase == game.Phase.INTRO and game._round_no == round_no, what + ": Runde %d beginnt nicht" % round_no)
		var alive: int = game._alive.size()
		_check(game._fights.size() == alive / 2 and (game._bye >= 0) == (alive % 2 == 1),
				what + ", Runde %d: %d Kämpfe, Freilos %d bei %d" % [round_no, game._fights.size(), game._bye, alive])
		# Jeder Kampf in seiner Arena, alle anderen auf der Bank, niemand am selben Fleck
		var spots: Array[Vector3] = []
		for id: int in game._views:
			var view: FighterView = game._views[id]
			var index: int = game._arena_of.get(id, -1)
			_check(view.seated == (index < 0), what + ": Spieler %d sitzt falsch" % id)
			if index >= 0:
				_check(absf(view.position.x - Arena.origin_of(index).x) < FighterSim.HALF_WIDTH, what + ": Kämpfer nicht in seiner Arena")
			for other in spots:
				_check(other.distance_to(view.position) > 0.7, what + ": zwei Figuren am selben Fleck")
			spots.append(view.position)
		_advance(game) # Kampf beginnt
		_check(game._phase == game.Phase.FIGHT, what + ": Kampf beginnt nicht")
		# Gerade Arenen per K.o. (der Linke haut zu), ungerade per Zeitablauf mit mehr Leben rechts
		for i in game._fights.size():
			var fight: Dictionary = game._fights[i]
			var a: int = fight["a"]
			var b: int = fight["b"]
			if i % 2 == 0:
				var heavy: FighterMove = game._hero_of(a).heavy
				var guard_hits := 0
				while not fight["over"] and guard_hits < 30:
					guard_hits += 1
					game._server_hit(a, b, heavy, Vector2(-1.0, 0.0), Vector2(0.0, 1.0))
				_check(fight["over"] and fight["winner"] == a and float(fight["hp"][b]) <= 0.0, what + ": K.o. beendet den Kampf nicht")
				lost_in[b] = round_no
			else:
				game._server_hit(b, a, game._hero_of(b).light, Vector2(1.0, 0.0), Vector2(0.0, 1.0))
		if game._phase == game.Phase.FIGHT:
			_advance(game) # Zeit abgelaufen
		for i in game._fights.size():
			var fight: Dictionary = game._fights[i]
			_check(fight["over"], what + ": Kampf %d nicht zu Ende" % i)
			if i % 2 == 1:
				_check(fight["winner"] == fight["b"], what + ": nach Zeitablauf gewinnt nicht, wer mehr Leben hat")
				lost_in[fight["a"]] = round_no
		_check(game._phase == game.Phase.RESULT, what + ": kein Ergebnis nach der Runde")
		_advance(game) # nächste Runde oder Ende
	_check(game._phase == game.Phase.DONE, what + ": Turnier endet nicht")
	_check(round_no == FightRules.rounds_needed(count), what + ": %d Runden" % round_no)
	# Erst das Schlussbild, dann die Tafel
	_check(game._finale.is_running() and GameManager.phase == GameManager.Phase.PLAYING, what + ": kein Schlussbild")
	_check(game._finale._left >= 3.9 and game._finale._left <= 4.0, what + ": Schlussbild %.1f s" % game._finale._left)
	game._finale.finish_now()
	_check(GameManager.phase == GameManager.Phase.ROUND_RESULTS, what + ": kein Rundenergebnis")
	var place_of := {}
	for r: Dictionary in GameManager.round_results:
		place_of[r["id"]] = r["place"]
	_check(place_of.size() == count, what + ": nicht alle im Ergebnis")
	_check(place_of.get(game._champion, 0) == 1 and not lost_in.has(game._champion), what + ": Turniersieger nicht Erster")
	for x: int in lost_in:
		for y: int in lost_in:
			if lost_in[x] > lost_in[y]:
				_check(place_of[x] < place_of[y], what + ": später ausgeschieden, aber nicht vorn")
			elif lost_in[x] == lost_in[y]:
				_check(place_of[x] == place_of[y], what + ": gleiche Runde, verschiedene Plätze")
	GameManager._server_return_to_lobby()
	await _frames(2)


## Was der Server ablehnt: Angriffe vor dem Kampf, während eines Angriffs, zu weit weg; Blocken.
func _test_server_checks() -> void:
	var game := await _start_game(4)
	_advance(game) # Heldenauswahl vorbei
	var fight: Dictionary = game._fights[game._fight_index_of(1)]
	var other: int = fight["b"] if fight["a"] == 1 else fight["a"]
	var other_view: FighterView = game._views[other]
	game._server_attack(other, "light", other_view.feet, Vector2.ZERO, 1, false)
	_check(not game._moves.has(other), "Angriff vor „KÄMPFT!“ angenommen")
	_advance(game)
	game._server_attack(other, "light", other_view.feet, Vector2.ZERO, 1, false)
	_check(game._moves.has(other), "Angriff im Kampf abgelehnt")
	var first: Dictionary = game._moves[other]
	game._server_attack(other, "heavy", other_view.feet, Vector2.ZERO, 1, false)
	_check(game._moves[other] == first, "zweiter Angriff mitten im ersten angenommen")
	game._moves.clear()
	game._ready_at.clear()
	game._latest[other] = [0.0, other_view.feet, Vector2.ZERO, 0]
	game._server_attack(other, "light", other_view.feet + Vector2(4.0, 0.0), Vector2.ZERO, 1, false)
	_check(game._moves.has(other) and (game._moves[other]["p0"] as Vector2).distance_to(other_view.feet) < 0.01,
			"Angriff von einem erfundenen Ort übernommen")
	game._server_attack(other, "nichts", other_view.feet, Vector2.ZERO, 1, false)
	# Blocken: der andere blockt und schaut zum Angreifer -> nur ein Bruchteil des Schadens
	game._moves.erase(other)
	var heavy: FighterMove = game._hero_of(1).heavy
	var from := Vector2(other_view.feet.x - 1.0, 0.0)
	other_view.flags = FighterSim.FLAG_GROUND | FighterSim.FLAG_BLOCK # schaut nach links, zum Angreifer
	var before := float(fight["hp"][other])
	game._server_hit(1, other, heavy, from, other_view.feet)
	var blocked := before - float(fight["hp"][other])
	_check(absf(blocked - heavy.damage * heavy.chip) < 0.01, "Block: %.1f Schaden statt %.1f" % [blocked, heavy.damage * heavy.chip])
	# Mitten im eigenen Angriff hilft der Block-Zustand nicht (Server weiß es besser)
	game._moves[other] = { "key": "light", "move": game._hero_of(other).light, "hero": game._hero_of(other),
			"t0": game._now(), "p0": other_view.feet, "v0": Vector2.ZERO, "face": -1, "crouched": false,
			"hit": false, "canceled": false, "spawned": false }
	before = float(fight["hp"][other])
	game._server_hit(1, other, heavy, from, other_view.feet)
	_check(absf(before - float(fight["hp"][other]) - heavy.damage) < 0.01, "Block mitten im eigenen Angriff wirkt")
	_check(game._moves[other]["canceled"], "Treffer bricht den Angriff des Getroffenen nicht ab")
	# Von hinten hilft Blocken nicht
	other_view.flags = FighterSim.FLAG_GROUND | FighterSim.FLAG_BLOCK | FighterSim.FLAG_RIGHT
	before = float(fight["hp"][other])
	game._server_hit(1, other, heavy, from, other_view.feet)
	_check(absf(before - float(fight["hp"][other]) - heavy.damage) < 0.01, "Block von hinten wirkt")
	# Der eigene Kämpfer bekommt Rückstoß und ist benommen
	game._server_hit(other, 1, heavy, from + Vector2(3.0, 0.0), Vector2.ZERO)
	_check(game._sim.hitstun > 0.0 and game._sim.vel.length() > 0.5, "Treffer kommt beim eigenen Kämpfer nicht an")
	# Kombo-Grenze auf dem Server: der COMBO_MAX-te Treffer in Folge lässt den Gegner ausbrechen
	game._combo.clear()
	other_view.flags = FighterSim.FLAG_GROUND
	var jab: FighterMove = game._hero_of(1).light
	var last := {}
	for i in FightRules.COMBO_MAX:
		_check(not game._is_guarded(other), "Gegner zu früh unverwundbar (%d. Treffer)" % (i + 1))
		var hp_before := float(fight["hp"][other])
		game._server_hit(1, other, jab, from, other_view.feet)
		_check(float(fight["hp"][other]) < hp_before, "Kombo-Treffer %d zählt nicht" % (i + 1))
		last = game._combo[other]
	_check(game._is_guarded(other), "nach %d Treffern in Folge nicht ausgebrochen" % FightRules.COMBO_MAX)
	_check(float(last["stun_end"]) - game._now() <= FightRules.BREAK_STUN + 0.01, "Ausbrechen: zu lange benommen")
	_check(float(game._stun_until[other]) - game._now() <= FightRules.BREAK_STUN + 0.01, "Ausbrechen: Server hält Angriffe zu lange zurück")
	# Ein Schlag, der den Ausgebrochenen genau trifft, zählt nicht
	game._moves.clear()
	game._moves[1] = { "key": "light", "move": jab, "hero": game._hero_of(1), "t0": game._now() - jab.startup - 0.01,
			"p0": other_view.feet - Vector2(0.7, 0.0), "v0": Vector2.ZERO, "face": 1, "crouched": false,
			"hit": false, "canceled": false, "spawned": false }
	var guarded_hp := float(fight["hp"][other])
	game._server_physics(0.0)
	_check(float(fight["hp"][other]) == guarded_hp, "Ausgebrochener wird trotzdem getroffen")
	# Greift er selbst an, ist er wieder verwundbar
	game._moves.clear()
	game._stun_until.clear()
	game._ready_at.clear()
	game._latest[other] = [0.0, other_view.feet, Vector2.ZERO, 0]
	game._server_attack(other, "light", other_view.feet, Vector2.ZERO, -1, false)
	_check(not game._is_guarded(other), "Unverwundbar trotz eigenem Angriff")
	game._moves.erase(other)
	game._moves[1] = { "key": "light", "move": jab, "hero": game._hero_of(1), "t0": game._now() - jab.startup - 0.01,
			"p0": other_view.feet - Vector2(0.7, 0.0), "v0": Vector2.ZERO, "face": 1, "crouched": false,
			"hit": false, "canceled": false, "spawned": false }
	game._server_physics(0.0)
	_check(float(fight["hp"][other]) < guarded_hp, "derselbe Schlag trifft ohne Schutz nicht (Prüfung oben wertlos)")
	game.force_finish()
	GameManager._server_return_to_lobby()
	await _frames(2)


## Geht jemand mitten im Kampf, gewinnt sein Gegner.
func _test_player_leaves() -> void:
	var game := await _start_game(6)
	_advance(game)
	_advance(game)
	var fight: Dictionary = game._fights[0]
	var leaver: int = fight["a"] if fight["a"] != 1 else fight["b"]
	var stays: int = fight["b"] if leaver == fight["a"] else fight["a"]
	NetworkManager.players.erase(leaver)
	game.on_player_left(leaver)
	_check(fight["over"] and fight["winner"] == stays, "Gegner gewinnt nicht, wenn einer geht")
	_check(not game._alive.has(leaver) and game._next.has(stays), "Ausgeschiedener bleibt im Turnier")
	game.force_finish()
	GameManager._server_return_to_lobby()
	await _frames(2)


# --- Tipps der Bank ---------------------------------------------------------------------

## Der Server nimmt nur gültige Tipps an (ausgeschieden, richtige Runde, Kampf läuft, Kämpfer dieses Kampfs, rechtzeitig).
func _test_tips() -> void:
	var game := await _start_game(6)
	_advance(game)
	_advance(game)
	_check(not game._hud.tips.visible, "Tippzettel schon in der ersten Runde")
	# Spieler 1 verliert, damit er selbst auf der Bank sitzt
	for i in game._fights.size():
		var fight: Dictionary = game._fights[i]
		var loser: int = 1 if 1 in [fight["a"], fight["b"]] else fight["b"]
		game._end_fight(i, fight["a"] if loser == fight["b"] else fight["b"], loser, "K.O.!")
	_advance(game)
	_check(game._out.has(1) and game._hud.tips.visible and game._hud.tips.is_open, "kein Tippzettel auf der Bank")
	_check(game._hud.tips.rows.size() == game._fights.size() and game._fights.size() == 1, "Tippzettel: falsche Zahl Kämpfe")
	var duel: Dictionary = game._fights[0]
	var a: int = duel["a"]
	game._rpc_tip(game._round_no - 1, 0, a)
	game._rpc_tip(game._round_no, 5, a)
	game._rpc_tip(game._round_no, -1, a)
	game._rpc_tip(game._round_no, 0, 1)
	_check(game.event_counts["tipp"] == 0 and game._my_picks.is_empty(), "ungültiger Tipp angenommen")
	game._rpc_tip(game._round_no, 0, duel["b"])
	game._rpc_tip(game._round_no, 0, a) # umentschieden
	_check(game._my_picks == { 0: a }, "Tipp nicht bestätigt")
	_advance(game)
	game._tips_left = -1.0
	game._rpc_tip(game._round_no, 0, duel["b"])
	_check(game._my_picks == { 0: a }, "Tipp nach dem Annahmeschluss angenommen")
	game._update_tips(0.0)
	_check(not game._hud.tips.is_open and game._hud.tips.visible, "Tippzettel wird nach dem Schluss nicht klein")
	game._end_fight(0, a, duel["b"], "K.O.!")
	_check(game._tips.score_of(1) == [1, 1] and game._my_tips == [1, 1], "richtiger Tipp zählt nicht")
	# Finale: Einer geht mitten im Kampf, der Tipp verfällt
	_advance(game)
	duel = game._fights[0]
	game._rpc_tip(game._round_no, 0, duel["a"])
	game._on_go(10.0)
	NetworkManager.players.erase(duel["b"])
	game.on_player_left(duel["b"])
	_check(game._tips.score_of(1) == [1, 1] and game._my_tips == [1, 1], "Tipp auf einen abgebrochenen Kampf zählt")
	# Wer noch im Turnier ist, tippt nicht
	_check(not game._may_tip(duel["a"]) and game._may_tip(1), "falsche Leute tippen")
	_advance(game)
	_check(game._finale.is_running(), "kein Schlussbild nach dem Finale")
	await _frames(1)
	_check(game._finale._banner.note == "Bester Riecher: Spieler 01, 1 von 1", "Zeile im Schlussbild: „%s“" % game._finale._banner.note)
	game.force_finish()
	_check(GameManager.phase == GameManager.Phase.ROUND_RESULTS, "force_finish beendet das Schlussbild nicht")
	var points := {}
	for r: Dictionary in GameManager.round_results:
		points[r["id"]] = r["place"]
	_check(points[1] == 3, "Tipps verändern die Platzierung: Platz %d" % points[1])
	GameManager._server_return_to_lobby()
	await _frames(2)


## Tribüne im Turnier: Kein Name liegt auf einem anderen oder unter einer Anzeige, egal wie die Kämpfer stehen, ob man zuschaut oder
## selbst kämpft; wenige sitzen weiter auseinander als viele.
func _test_bench() -> void:
	var before := get_window().size
	get_window().size = Vector2i(1280, 720)
	var gaps := {}
	for own: bool in [false, true]:
		for count: int in [3, 4, 8, 12]:
			var game := await _start_game(count)
			_advance(game)
			while game._alive.size() > 2:
				_check(game._on_benches > 0 or game._camera.global_position.y < 2.4, "%d Spieler: Kamera ohne Zuschauer verstellt" % count)
				for i in game._fights.size():
					var fight: Dictionary = game._fights[i]
					var loser: int = fight["b"]
					if 1 in [fight["a"], fight["b"]]:
						loser = game._opponent_of(1) if own else 1
					game._end_fight(i, game._opponent_of(loser), loser, "K.O.!")
				_advance(game)
			for id: int in game._views:
				(game._views[id] as FighterView).character.set_display_name("Alexandra Mey %02d" % id) # länger darf ein Name nicht sein
			var fight: Dictionary = game._fights[0]
			for fighting: bool in [false, true]: # erst die Ansage mit Tippzettel, dann der Kampf
				if fighting:
					_advance(game)
					game._update_tips(99.0)
				# In der Ansage stehen beide still auf ihren Startplätzen
				for spots: Array in [[-1.0, 1.0], [-6.0, -4.5], [4.5, 6.0], [-6.0, 6.0]] if fighting else [[-game.START_X, game.START_X]]:
					for side in 2:
						(game._views[fight["b" if side else "a"]] as FighterView).show_at(Vector3.ZERO, Vector2(spots[side], 0), 1 - 2 * side, 1)
					game._update_hud()
					game._hud._place_tips()
					game._snap_camera()
					var what := "Tribüne, %d Spieler, selbst %s, Kampf %s, Kämpfer bei %s" % [count, own, fighting, spots]
					var rects: Array = game._bench_names.rects.values()
					_check(rects.size() == count - 2 or absf(spots[0] + spots[1]) > 0.1, what + ": nur %d Namen zu sehen" % rects.size())
					_check(not _name_on_text(game), what + ": Name auf Held und Rolle oder auf „Du schaust zu“")
					for i in rects.size():
						for j in i:
							_check(not rects[i].intersects(rects[j]), what + ": zwei Namen übereinander")
						for board: Rect2 in game._hud.top_rects():
							_check(not rects[i].intersects(board), what + ": Name unter einer Anzeige")
						for id: int in [fight["a"], fight["b"]]:
							_check(not rects[i].intersects(game._bench_names.fighter_rect(game._views[id], game._camera)), what + ": Name auf dem eines Kämpfers")
			# Beide laufen hin und her: Auch unterwegs darf kein Name über einen anderen gleiten
			var crossed := 0
			for step in 240:
				for side in 2:
					var x := 5.5 * sin(step / 60.0 * (1.7 if side else 2.6)) + side
					(game._views[fight["b" if side else "a"]] as FighterView).show_at(Vector3.ZERO, Vector2(x, 0), 1 - 2 * side, 1)
				game._update_camera(DT)
				var places := _shown_names(game)
				for i in places.size():
					crossed += 1 if range(i).any(func(j: int) -> bool: return places[i].grow(-2.0).intersects(places[j])) else 0
			_check(crossed == 0, "Tribüne, %d Spieler, selbst %s: Namen laufen im Kampf %d-mal übereinander" % [count, own, crossed])
			game._end_fight(0, fight["a"], fight["b"], "K.O.!") # Ergebnis: ohne Uhr, aber mit dem Namen der Runde
			game._update_hud()
			game._snap_camera()
			var title: Rect2 = game._hud._round.get_global_rect()
			title = Rect2(title.get_center() - game._hud._round.get_minimum_size() / 2.0, game._hud._round.get_minimum_size())
			for id: int in game._bench_names.rects:
				_check(not game._bench_names.rects[id].intersects(title), "Tribüne, %d Spieler: Name %d auf der Runde" % [count, id])
			_check(not _name_on_text(game), "Tribüne, %d Spieler, selbst %s: Name beim Ergebnis auf Held und Rolle oder auf „Du schaust zu“" % [count, own])
			(game._views[game._next[0]] as FighterView).cheer_to_camera() # im Spiel jubelt er da schon eine Weile
			game._finish_tournament()
			game._finale._process(3.0) # Kamera beim Sieger
			game._snap_camera()
			var names: Array = game._bench_names.rects.values()
			_check(game._finale.is_shown() and (count < 12 or not names.is_empty()), "Schlussbild, %d Spieler: keine Namen auf der Tribüne" % count)
			for i in names.size():
				_check(names[i].position.y >= 54.0, "Schlussbild, %d Spieler: Name unter dem Balken oben" % count)
				_check(range(i).all(func(j: int) -> bool: return not names[i].intersects(names[j])), "Schlussbild, %d Spieler: zwei Namen übereinander" % count)
			var xs: Array = game._out.filter(func(id: int) -> bool: return game._views[id].seated).map(func(id: int) -> float: return game._views[id].position.x)
			xs.sort()
			if count > 3:
				gaps[count] = xs[1] - xs[0]
			GameManager._server_return_to_lobby()
			await _frames(2)
	_check(gaps[4] > gaps[12] + 1.0, "Tribüne: wenige sitzen so eng wie viele %s" % gaps)
	get_window().size = before


## Wo die Namen der Tribüne gerade wirklich stehen (aus den Schildern gelesen, nicht aus der Rechnung).
func _shown_names(game: Node) -> Array[Rect2]:
	var places: Array[Rect2] = []
	for id: int in game._bench_names.rects:
		var tag: Label3D = game._views[id].character.get_node("Model/NameTag")
		var size: Vector2 = game._bench_names.rects[id].size
		var middle: Vector2 = game._camera.unproject_position(tag.global_position) - Vector2(0, tag.offset.y * game._bench_names._letter(tag, game._camera))
		places.append(Rect2(middle - size / 2.0, size))
	return places


## Liegt ein Name der Tribüne auf „Ritter Rüdiger · …“ unter den Balken oder auf „Du schaust zu: …“?
func _name_on_text(game: Node) -> bool:
	var texts: Array[Rect2] = []
	for side in 2:
		var label: Label = game._hud._heroes[side]
		var width := label.get_minimum_size().x
		var place := label.get_global_rect()
		texts.append(Rect2(place.end.x - width if side else place.position.x, place.position.y, width, place.size.y))
	if game._spectate_banner and game._spectate_banner.visible:
		texts.append(game._spectate_banner.rect())
	return game._bench_names.rects.values().any(func(name_rect: Rect2) -> bool:
		return texts.any(func(text: Rect2) -> bool: return text.intersects(name_rect)))


func _test_tip_count() -> void:
	var names := func(id: int) -> String: return ["", "Lena", "Tim", "Ben", "Ida"][id]
	var tips := BenchTips.new()
	_check(Loc.german(tips.best_line([1, 2, 3], names)) == "", "Zeile ohne Tipps")
	for i in 7: # Lena 5 von 7, Tim 4 von 7, Ben 5 von 8
		tips.new_round()
		tips.place(1, 0, 10 if i < 5 else 11)
		tips.place(2, 0, 10 if i < 4 else 11)
		tips.place(3, 0, 10 if i < 5 else 11)
		tips.settle(0, 10)
	_check(Loc.german(tips.best_line([1, 2, 3], names)) == "Bester Riecher: Lena und Ben, 5 von 7", "Gleichstand: " + Loc.german(tips.best_line([1, 2, 3], names)))
	tips.place(3, 1, 11)
	tips.settle(1, 10)
	_check(Loc.german(tips.best_line([1, 2, 3], names)) == "Bester Riecher: Lena, 5 von 7", "bessere Quote vorn: " + Loc.german(tips.best_line([1, 2, 3], names)))
	_check(Loc.german(tips.best_line([2], names)) == "Bester Riecher: Tim, 4 von 7", "wer weg ist, zählt mit")
	tips.settle(0, 10)
	_check(tips.score_of(1) == [5, 7], "Kampf zählt doppelt")
	tips.new_round()
	tips.place(4, 0, 9)
	tips.drop(0)
	tips.settle(0, 9)
	_check(tips.score_of(4) == [0, 0], "verfallener Tipp zählt")


# --- Darstellung --------------------------------------------------------------------------

## Die Trefferpause hält nur das Bild an: Ort, Zustand und Tempo der Rechnung laufen weiter.
func _test_hold() -> void:
	var game := await _start_game(2)
	_advance(game)
	_advance(game)
	game.set_process(false)
	game.set_physics_process(false)
	var twin := FighterSim.new(game._hero_of(1))
	twin.reset(game._sim.pos.x, game._sim.facing)
	twin.frozen = false
	game._sim.reset(game._sim.pos.x, game._sim.facing)
	game._sim.frozen = false
	var view: FighterView = game._views[1]
	view.set_process(false)
	var other: int = game._opponent_of(1)
	game._server_hit(other, 1, game._hero_of(other).heavy, Vector2(game._sim.pos.x + 1.0, 0.0), Vector2.ZERO)
	twin.apply_hit(game._sim.vel / game._sim.hero.knockback_taken, game._sim.hitstun, false)
	_check(view.is_held() and is_equal_approx(view._hold, 0.1), "schwerer Treffer: Pause %.2f s" % view._hold)
	var stood := view.position
	var same := true
	var stopped := true
	for i in 40:
		game._sim.tick(DT, _in(1.0), null)
		twin.tick(DT, _in(1.0), null)
		game._update_local_view()
		stopped = stopped and (i > 4 or view.position == stood)
		same = same and game._sim.pos == twin.pos and view.feet == game._sim.pos and game._server_view(1)[0] == game._sim.pos
		view._process(DT)
	_check(stopped, "Bild steht in der Trefferpause nicht still")
	_check(same, "Trefferpause verändert Rechnung oder Serversicht")
	_check(view.position.distance_to(Arena.origin_of(0) + Vector3(view.feet.x, view.feet.y, 0.0)) < 0.02, "Bild holt nach der Pause nicht auf")
	_check(FighterFx.hold_time(false, false, false) == 0.05 and FighterFx.hold_time(false, true, false) == 0.1
			and FighterFx.hold_time(false, true, true) == 0.25, "Länge der Trefferpausen")
	# Neuer Platz mitten in der Pause: sofort dort
	view.hold(0.25, true)
	view.place_at(Vector3.ZERO, 3.0, -1)
	_check(not view.is_held() and view.position == Vector3(3.0, 0.0, 0.0), "Pause wandert in die nächste Runde mit")
	game.force_finish()
	GameManager._server_return_to_lobby()
	await _frames(2)


## Haltungen aller Angriffe: vollständig, ohne Sprünge, der Schlag ist im Trefferfenster gestreckt; jeder Held hat eine Siegerpose.
func _test_poses() -> void:
	var wins := {}
	for hero: FighterHero in HeroRegistry.all():
		for key in ["light", "heavy", "special"]:
			var move := hero.move(key)
			var last := FighterView.attack_pose(move.pose, move, 0.0)
			var t := 0.0
			var jump := 0.0
			while t < move.total():
				t += 0.002
				var pose := FighterView.attack_pose(move.pose, move, t)
				if pose.is_empty():
					break
				_check(pose.size() == FighterView.CHANNELS.size() or t > 0.01, "%s/%s: Haltung unvollständig" % [hero.id, key])
				jump = maxf(jump, (pose["arm_r"] as Vector2).distance_to(last["arm_r"]))
				jump = maxf(jump, absf(pose["leg_r"] - last["leg_r"]))
				jump = maxf(jump, absf(pose["lean"] - last["lean"]))
				last = pose
			_check(jump < 0.45, "%s/%s: Haltung springt um %.2f" % [hero.id, key, jump])
			_check(t > move.startup + move.active + move.recovery * 0.8, "%s/%s: kein Nachschwung" % [hero.id, key])
		var win := FighterView.victory_pose(hero.id, 0.9)
		_check(win.size() == FighterView.CHANNELS.size(), hero.id + ": keine Siegerpose")
		wins[str(win)] = true
	_check(wins.size() == HeroRegistry.all().size(), "zwei Helden jubeln gleich")
	_check(FighterView.victory_pose("gibtsnicht", 1.0).is_empty(), "unbekannter Held ohne normalen Jubel")


## Längstes mögliches Turnier (jeder Kampf bis zum Zeitlimit) samt Schlussbild gegen max_duration.
func _test_duration() -> void:
	var script: Script = load("res://minigames/mongo_fighters/mongo_fighters.gd")
	var limit: float = MinigameRegistry.get_info("mongo_fighters").max_duration
	for count in range(2, 13):
		var time: float = script.SELECT_TIME + script.FINALE_TIME
		var alive: int = count
		while alive > 1:
			time += script.INTRO_TIME + FightRules.fight_time(alive, count) + (script.RESULT_TIME if alive > 2 else script.LAST_RESULT_TIME)
			alive = (alive + 1) / 2
		if count == 12:
			print("Längstes Turnier mit 12 Spielern samt Schlussbild: %.1f s von %.0f s" % [time, limit])
		_check(time < limit - 30.0, "%d Spieler: Turnier dauert bis zu %.0f s" % [count, time])


## Die Hinweiszeile im Kampf zeigt für Neulinge nur Schlag und Spezial.
func _test_fight_hint() -> void:
	var hint: String = load("res://minigames/mongo_fighters/mongo_fighters.gd").fight_hint()
	_check(hint.contains("Schlag") and hint.contains("Spezial"), "Hinweiszeile nennt Schlag und Spezial")
	for word in ["springen", "ducken", "blocken", "schwer", "leicht"]:
		_check(not hint.contains(word), "Hinweiszeile nennt nicht mehr: " + word)
	_check(not hint.contains("{"), "Hinweiszeile: Platzhalter ersetzt")
