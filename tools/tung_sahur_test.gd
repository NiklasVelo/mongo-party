extends Node
## Test des Minispiels „Tung Tung Tung Sahur“ ohne Fenster (als Szene, weil das Spiel die
## Autoloads braucht):
##   godot --headless --path . res://tools/tung_sahur_test.tscn
## Endet mit 0 (alles gut) oder 1. Der Weg über das echte Netz: tools/tung_sahur_lauf.sh

const MinigameRegistry := preload("res://core/minigame_registry.gd")
const ModeSettings := preload("res://core/mode_settings.gd")
const GameScene := preload("res://minigames/tung_sahur/tung_sahur.tscn")
const Tung := preload("res://minigames/tung_sahur/tung_sahur.gd")
const Map := preload("res://minigames/tung_sahur/tung_map.gd")
const TungLook := preload("res://minigames/tung_sahur/tung_look.gd")
const CosmeticRegistry := preload("res://core/cosmetics/cosmetic_registry.gd")
const PlayerStore := preload("res://core/player_store.gd")
const PLAYERS := 12

var _failed := 0
var _checks := 0
var _done: Array[String] = []
var _ranking: Array = []


func _ready() -> void:
	# Host ohne Netzwerk: Meldungen landen direkt beim „Server“. Spieler 1 ist man selbst.
	NetworkManager.mode = NetworkManager.Mode.HOST
	for id in range(1, PLAYERS + 1):
		NetworkManager.players[id] = { "name": "Spieler %d" % id, "color": id, "ready": true, "order": id, "cosmetics": {} }
	GameManager.phase = GameManager.Phase.PLAYING
	GameManager._phase_time_left = 10000.0
	await _frames(2)
	_test_info()
	await _test_start()
	await _test_swing()
	await _test_flight()
	await _test_drum()
	await _test_throw()
	await _test_hunter_wins()
	await _test_time_up()
	await _test_leaving()
	await _test_two_players()
	await _test_look()
	# Ein Skriptfehler bricht nur die eine Funktion ab, das darf nicht als bestanden gelten
	_check(_done.size() == 11, "nicht bis zum Ende gekommen: %s" % [_done])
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


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


## Neue Runde mit count Spielern (Spieler 1 = lokal), hunter ist der Jäger. grace_over: sofort loslegen.
func _start(count: int, hunter: int, grace_over := true) -> Tung:
	_ranking = []
	var game: Tung = GameScene.instantiate()
	for id in range(1, count + 1):
		game.players.append(id)
	game.info = MinigameRegistry.get_info("tung_sahur")
	game.forced_hunter = hunter
	add_child(game)
	game.finished.connect(func(ranking: Array) -> void: _ranking = ranking)
	game.setup(game.players, [])
	game.start()
	if grace_over:
		game._grace_left = 0.0
	return game


## Spieler an eine Stelle stellen (fremde Figuren folgen sonst ihrem Netzwerkzustand).
func _put(game: Tung, id: int, pos: Vector3) -> void:
	var avatar := game._avatars.get_avatar(id)
	avatar.global_position = pos
	avatar.velocity = Vector3.ZERO
	if not avatar.is_local:
		avatar.apply_remote(pos, 0.0, "idle")


## Alle weit weg parken, nur die Genannten stehen dort, wo sie sollen.
func _park(game: Tung, except: Array) -> void:
	var i := 0
	for id in game.players:
		if not except.has(id):
			_put(game, id, Vector3(-28.0 + i * 1.5, 0.05, 5.0))
			i += 1


func _test_info() -> void:
	var info := MinigameRegistry.get_info("tung_sahur")
	_check(info != null and info.title == "Tung Tung Tung Sahur", "nicht angemeldet")
	_check(info.supports_solo and not info.supports_teams, "muss solo sein")
	_check(info.min_players == 2 and info.max_players >= PLAYERS, "Spielerzahl")
	_check(not info.off_by_default, "Host-Schalter: soll anfangs an sein")
	_check(info.description.length() < 260, "Beschreibung zu lang")
	_check(MinigameRegistry.all_infos().any(func(i: MinigameInfo) -> bool: return i.id == "tung_sahur"), "nicht in der Liste")
	var off := ModeSettings.defaults()["off"] as Array
	_check(not off.has("tung_sahur"), "standardmäßig ausgeschaltet")
	var others: Array = []
	for i in MinigameRegistry.all_infos():
		if i.id != "tung_sahur":
			others.append(i.id)
	_check(MinigameRegistry.any_playable(2, false, others), "bei zwei Spielern nicht spielbar")
	_check(not MinigameRegistry.any_playable(1, false, others), "allein spielbar")
	_check(MinigameRegistry.pick(PLAYERS, [], false, others).id == "tung_sahur", "Host-Schalter wirkt nicht")
	var picked := false
	for i in 300:
		picked = picked or MinigameRegistry.pick(5, [], false).id == "tung_sahur"
	_check(picked, "kommt nie dran")
	# Zeitlimit: 1 Minute bei 2 Spielern, 10 Sekunden für jeden weiteren
	_check(Tung.time_limit(2) == 60.0 and Tung.time_limit(3) == 70.0 and Tung.time_limit(8) == 120.0
			and Tung.time_limit(12) == 160.0, "Zeitlimit stimmt nicht")
	_check(info.max_duration > Tung.time_limit(12) + Tung.GRACE, "max_duration reicht nicht für 12 Spieler")
	# Karte: Startplätze innerhalb, ohne zwei auf demselben Fleck
	for count in [2, 5, 12]:
		var spots := Map.spawn_points(count)
		_check(spots.size() == count, "Startplätze")
		for a in spots.size():
			_check(Map.inside(spots[a], 1.0) and absf(spots[a].z) < Map.HALF_Z, "Start außerhalb des Bahnsteigs")
			for b in range(a + 1, spots.size()):
				_check(spots[a].distance_to(spots[b]) > 2.0, "Startplätze zu dicht")
	_done.append("info")


func _test_start() -> void:
	var game := _start(PLAYERS, 3, false)
	_check(game._hunter == 3, "Jäger nicht gesetzt")
	_check(game._alive.size() == PLAYERS - 1 and not game._alive.has(3), "Gejagte falsch: %s" % [game._alive])
	_check(is_equal_approx(game._time_left, 160.0), "Zeit bei 12 Spielern: %s" % game._time_left)
	_check(game._avatars.avatars.size() == PLAYERS, "nicht alle Figuren")
	_check(game._bat_held.visible and game._bat_held.is_inside_tree(), "Jäger ohne Schläger")
	# Zufälliger Jäger, wenn nichts vorgegeben ist
	var seen := {}
	for i in 30:
		var g: Tung = GameScene.instantiate()
		for id in range(1, 6):
			g.players.append(id)
		add_child(g)
		g.setup(g.players, [])
		g.start()
		seen[g._hunter] = true
		g.free()
	_check(seen.size() >= 3, "Jäger nicht zufällig: %s" % [seen.keys()])
	# Am Anfang steht der Jäger still: Schläge zählen nicht
	_park(game, [3, 4])
	_put(game, 3, Vector3(0, 0.05, 0))
	_put(game, 4, Vector3(0, 0.05, -1.5))
	game._server_swing(3, 0.0)
	_check(game._alive.has(4), "Schlag in der Schonzeit")
	game._grace_left = 0.0
	game.free()
	_done.append("start")


func _test_swing() -> void:
	var game := _start(PLAYERS, 3)
	_park(game, [3, 4, 5, 6, 7])
	_put(game, 3, Vector3(0, 0.05, 0))
	_put(game, 4, Vector3(0, 0.05, -1.5)) # davor, in Reichweite
	_put(game, 5, Vector3(0, 0.05, 1.5)) # dahinter
	_put(game, 6, Vector3(0, 0.05, -4.0)) # davor, zu weit
	_put(game, 7, Vector3(1.0, 0.05, -1.0)) # schräg davor
	game._server_swing(5, 0.0)
	_check(game._alive.size() == PLAYERS - 1, "Nicht-Jäger schlägt")
	game._server_swing(3, NAN)
	_check(game._alive.size() == PLAYERS - 1, "NaN wird angenommen")
	game._server_swing(3, 0.0)
	_check(not game._alive.has(4) and not game._alive.has(7), "Treffer vor dem Jäger fehlt")
	_check(game._alive.has(5) and game._alive.has(6), "getroffen, obwohl hinten bzw. zu weit")
	_check(game._out_order == [4, 7] or game._out_order == [7, 4], "Reihenfolge der ausgeschiedenen")
	_check(game._get_avatar_hidden(4), "Getroffener bleibt sichtbar")
	# Abklingzeit: sofort noch einmal geht nicht, später schon
	_put(game, 6, Vector3(0, 0.05, -1.5))
	game._server_swing(3, 0.0)
	_check(game._alive.has(6), "Abklingzeit des Schlags fehlt")
	await _wait(Tung.SWING_COOLDOWN + 0.2)
	game._server_swing(3, 0.0)
	_check(not game._alive.has(6), "Schlag nach der Abklingzeit trifft nicht")
	# Blickrichtung zählt: nach rechts schlagen (Yaw -90° = +X)
	_put(game, 8, Vector3(2.0, 0.05, 0))
	await _wait(Tung.SWING_COOLDOWN + 0.2)
	game._server_swing(3, 0.0)
	_check(game._alive.has(8), "trifft zur Seite")
	await _wait(Tung.SWING_COOLDOWN + 0.2)
	game._server_swing(3, -PI / 2.0)
	_check(not game._alive.has(8), "Schlag nach rechts trifft nicht")
	game.free()
	_done.append("schlag")


func _test_flight() -> void:
	var game := _start(PLAYERS, 3)
	_park(game, [3, 4])
	_put(game, 3, Vector3(0, 0.05, 0))
	_put(game, 4, Vector3(0, 0.05, -1.5))
	game._server_swing(3, 0.0)
	_check(game._flights.size() == 1, "kein Flug")
	var holder: Node3D = game._flights[0]["holder"]
	var start := holder.global_position
	var max_y := start.y
	var max_dist := 0.0
	var landed_at := -1.0
	var t := 0.0
	var dedicated_trail := game._flights[0]["trail"] as CPUParticles3D
	_check(dedicated_trail != null and dedicated_trail.emitting, "keine Flugspur")
	while t < 4.0 and is_instance_valid(holder):
		await get_tree().process_frame
		t += get_process_delta_time()
		max_y = maxf(max_y, holder.global_position.y)
		max_dist = maxf(max_dist, Vector2(holder.global_position.x - start.x, holder.global_position.z - start.z).length())
		if landed_at < 0.0 and game._flights.size() > 0 and game._flights[0]["landed"]:
			landed_at = t
	_check(max_y - start.y > 8.0, "Flug nicht hoch genug (%.1f)" % (max_y - start.y))
	_check(max_dist > 25.0, "Flug nicht weit genug (%.1f)" % max_dist)
	_check(landed_at > 1.0 and landed_at < 3.0, "Landung nach %.1f s" % landed_at)
	# Richtung: nach vorn (-Z), weg vom Jäger
	_check(holder.global_position.z < -20.0 and absf(holder.global_position.x) < 3.0, "falsche Richtung (%s)" % holder.global_position)
	await _wait(3.0)
	_check(game._flights.is_empty(), "Flug wird nicht aufgeräumt")
	# Dieselbe Bahn auf jedem Rechner: zwei Flüge mit denselben Angaben enden am selben Ort
	game._launch(9, Vector3(5, 0.05, 2), Vector3(0, 0, -1))
	game._launch(10, Vector3(5, 0.05, 2), Vector3(0, 0, -1))
	await _wait(2.9)
	var ends: Array[Vector3] = []
	for flight in game._flights:
		_check(flight["landed"], "noch in der Luft")
		ends.append((flight["holder"] as Node3D).global_position)
	_check(ends.size() == 2 and ends[0].distance_to(ends[1]) < 0.6, "Flugbahnen unterschiedlich (%s)" % [ends])
	game.free()
	_done.append("flug")


func _test_drum() -> void:
	var game := _start(PLAYERS, 3)
	await _wait(0.2)
	var own := game._avatars.local_avatar
	_check(own.speed_factor == 1.0, "ohne Trommel langsam")
	game._server_drum(4)
	_check(game._slow_until < 0.0, "Nicht-Jäger trommelt")
	game._server_drum(3)
	await _frames(2)
	_check(game._slow_until > game._elapsed, "Trommel wirkt nicht")
	_check(is_equal_approx(own.speed_factor, Tung.DRUM_SLOW), "Gejagte nicht langsamer (%s)" % own.speed_factor)
	var until: float = game._slow_until
	game._server_drum(3)
	_check(game._slow_until == until, "Abklingzeit der Trommel fehlt")
	game._elapsed = until + 0.1
	await _frames(2)
	_check(own.speed_factor == 1.0, "bleibt langsam")
	# Die Trommel macht niemanden raus
	_check(game._alive.size() == PLAYERS - 1, "Trommel trifft")
	game._srv_drum_cd = 0.0
	game._grace_left = 0.0
	game.free()
	_done.append("trommel")


func _test_throw() -> void:
	var game := _start(PLAYERS, 3)
	_park(game, [3, 4, 5])
	# Freie Bahn zwischen Säulen (x = -9 und 0) und Automat (x = -1): Wurf nach vorn (-Z)
	_put(game, 3, Vector3(-4.5, 0.05, 0))
	_put(game, 4, Vector3(-4.5, 0.05, -5.0))
	_put(game, 5, Vector3(10.0, 0.05, 0)) # seitlich: wird nicht getroffen
	game._server_throw(4, 0.0)
	_check(not game._bat_on, "Nicht-Jäger wirft")
	game._server_throw(3, 0.0)
	_check(game._bat_on and game._bat_flying.visible and not game._bat_held.visible, "Wurf startet nicht")
	game._server_throw(3, 0.0)
	_check(game._bat_dist == 0.0, "zweiter Wurf während des Flugs")
	game._server_swing(3, 0.0)
	_check(game._alive.has(4), "Schlag ohne Schläger")
	var t := 0.0
	while game._bat_on and t < 6.0:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
	_check(not game._alive.has(4), "Wurf trifft nicht")
	_check(game._alive.has(5), "Wurf trifft den Falschen")
	_check(not game._bat_on and t < 5.0, "Schläger kommt nicht zurück (%.1f s)" % t)
	_check(game._bat_held.visible and not game._bat_flying.visible, "Schläger nicht wieder in der Hand")
	game._server_throw(3, 0.0)
	_check(not game._bat_on, "Wurf ohne Abklingzeit")
	_check(game._srv_throw_cd > 5.0, "Abklingzeit des Wurfs fehlt")
	# Ein Pfosten stoppt den Flug: die Säule bei x = -27, z = ±2,6
	game._srv_throw_cd = 0.0
	_put(game, 3, Vector3(-23.0, 0.05, 2.6))
	game._srv_swing_cd = 0.0
	game._server_throw(3, PI / 2.0) # nach links (-X)
	var steps := 0
	while game._bat_on and steps < 600 and not game._bat_back:
		await get_tree().physics_frame
		steps += 1
	_check(game._bat_back and game._bat_pos.x > -27.5, "Schläger fliegt durch die Säule (%s)" % game._bat_pos)
	game.free()
	_done.append("wurf")


func _test_hunter_wins() -> void:
	var game := _start(4, 2)
	_park(game, [2, 1, 3, 4])
	_put(game, 2, Vector3(0, 0.05, 0))
	var order := [3, 1, 4]
	for i in order.size():
		_put(game, order[i], Vector3(0, 0.05, -1.5))
		game._server_swing(2, 0.0)
		_check(not game._alive.has(order[i]), "Treffer %d" % i)
		if i < order.size() - 1:
			_check(not game.is_finished(), "zu früh zu Ende")
			await _wait(Tung.SWING_COOLDOWN + 0.2)
			for other in order:
				if game._alive.has(other):
					_put(game, other, Vector3(20, 0.05, 4))
	_check(game.is_finished(), "Jäger hat alle, aber das Spiel geht weiter")
	_check(_ranking.size() >= 3 and _ranking[0] == [2], "Jäger gewinnt nicht: %s" % [_ranking])
	_check(_ranking.size() >= 4 and _ranking[1] == [4] and _ranking[2] == [1] and _ranking[3] == [3],
			"Wer länger durchhält, ist besser: %s" % [_ranking])
	game.free()
	_done.append("jaeger")


func _test_time_up() -> void:
	var game := _start(PLAYERS, 5)
	_park(game, [5, 6])
	_put(game, 5, Vector3(0, 0.05, 0))
	_put(game, 6, Vector3(0, 0.05, -1.5))
	game._server_swing(5, 0.0)
	_check(not game._alive.has(6), "Vorbereitung")
	game._time_left = 0.05
	await _wait(0.3)
	_check(game.is_finished(), "Zeit läuft ab, Spiel endet nicht")
	_check(not _ranking.is_empty() and _ranking[0].size() == PLAYERS - 2 and not _ranking[0].has(5) and not _ranking[0].has(6),
			"Überlebende gewinnen nicht gemeinsam: %s" % [_ranking])
	_check(_ranking[-1] == [5], "Jäger muss bei Misserfolg Letzter sein: %s" % [_ranking])
	_check(_ranking[-2] == [6], "Ausgeschiedener vor dem Jäger: %s" % [_ranking])
	game.free()
	# force_finish des Frameworks zählt wie Zeitablauf
	game = _start(3, 1)
	game.force_finish()
	_check(game.is_finished() and _ranking[0].size() == 2, "force_finish")
	game.free()
	_done.append("zeit")


func _test_leaving() -> void:
	var game := _start(4, 2)
	game.on_player_left(3)
	_check(not game._alive.has(3) and not game.is_finished(), "Gejagter geht")
	game.on_player_left(4)
	game.on_player_left(1)
	_check(game.is_finished() and _ranking[0] == [2], "alle Gejagten weg: Jäger gewinnt nicht: %s" % [_ranking])
	game.free()
	game = _start(4, 2)
	game.on_player_left(2)
	_check(game.is_finished() and _ranking[0].size() == 3, "Jäger geht: Gejagte gewinnen nicht: %s" % [_ranking])
	game.free()
	_done.append("gehen")


func _test_two_players() -> void:
	var game := _start(2, 2)
	_check(is_equal_approx(game._time_left, 60.0), "Zeit bei zwei Spielern")
	_park(game, [2, 1])
	_put(game, 2, Vector3(0, 0.05, 0))
	_put(game, 1, Vector3(0, 0.05, -1.0))
	game._server_swing(2, 0.0)
	_check(game.is_finished() and _ranking[0] == [2] and _ranking[1] == [1], "Zwei Spieler: %s" % [_ranking])
	game.free()
	_done.append("zwei")


## Der Jäger wird sichtbar zu Tung Tung Tung Sahur, die anderen nicht; danach wieder zurück.
## Jeder Treffer zählt dem Jäger für „Triple-T“ (nur mit UID).
func _test_look() -> void:
	var game := _start(PLAYERS, 3)
	var hunter := game._avatars.get_avatar(3).character
	var other := game._avatars.get_avatar(4).character
	_check(TungLook.is_active(hunter) and not TungLook.is_active(other), "falsche Figur verwandelt")
	_check(hunter.get_node_or_null("Model/TungBody") != null and other.get_node_or_null("Model/TungBody") == null, "Holzkörper fehlt")
	_check(not (hunter.get_node("Model/Torso") as Node3D).visible and (other.get_node("Model/Torso") as Node3D).visible, "Rumpf der Figur")
	_check((hunter.get_node("Model/ArmR/Mesh") as Node3D).scale.x < 1.0 and (other.get_node("Model/ArmR/Mesh") as Node3D).scale.x == 1.0, "Arme")
	# Zweimal ändert nichts, Rückverwandlung stellt alles wieder her
	TungLook.apply(hunter)
	_check(hunter.get_node("Model").get_children().filter(func(n: Node) -> bool: return n.name == &"TungBody").size() == 1, "doppelt verwandelt")
	TungLook.revert(hunter, Color.RED)
	_check(not TungLook.is_active(hunter) and hunter.get_node_or_null("Model/TungBody") == null, "Rückverwandlung")
	_check((hunter.get_node("Model/Torso") as Node3D).visible and (hunter.get_node("Model/ArmR/Mesh") as Node3D).scale == Vector3.ONE, "Figur nicht wiederhergestellt")
	_check((hunter.get_node("Model/Head/EyeL") as Node3D).visible, "Augen nicht wieder da")
	TungLook.apply(hunter)
	# Gesicht: dieselbe Datei wie die Kosmetik (im Test ohne Fenster nur die Datei prüfen)
	_check(CosmeticRegistry.get_cosmetic(TungLook.FACE_ID) != null, "Gesichtsdatei fehlt")
	# Zählen: ein Jäger mit UID bekommt je Treffer einen Punkt
	var path := "user://tung_look_test.json"
	for ending in ["", ".neu"]:
		if FileAccess.file_exists(path + ending):
			DirAccess.remove_absolute(path + ending)
	var store := PlayerStore.new(path)
	PlayerProfiles._store = store
	var uid := "aaaa0000000000000000000000000000"
	NetworkManager._uids[3] = uid
	_park(game, [3, 4, 5])
	_put(game, 3, Vector3(0, 0.05, 0))
	_put(game, 4, Vector3(0, 0.05, -1.5))
	_put(game, 5, Vector3(0.5, 0.05, -1.2))
	game._server_swing(3, 0.0)
	_check(store.get_progress(uid)["counts"]["tung_hits"] == 2, "Treffer nicht gezählt: %s" % store.get_progress(uid)["counts"]["tung_hits"])
	game.free()
	# Die Figur ist weg, aber Weggeschlagene und Gejagte haben nie etwas bekommen
	NetworkManager._uids.erase(3)
	PlayerProfiles._store = null
	for ending in ["", ".neu"]:
		if FileAccess.file_exists(path + ending):
			DirAccess.remove_absolute(path + ending)
	_done.append("aussehen")
