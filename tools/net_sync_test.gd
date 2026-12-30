extends Node
## Test des Netz-Sync (Tickets 1997 und 2099) ohne Fenster (als Szene, weil GameManager und
## Menü die Autoloads brauchen):
##   godot --headless --path . res://tools/net_sync_test.tscn
## Prüft die Regeln (Standard je Minispiel, Bereinigung), dass „Aus“ genau der alte StateBuffer ist,
## was die Modi an einem simulierten Paketstrom (Laufzeit schwankt, Pakete fehlen) bewirken, die
## Verteilung durch den Server (nur der Spielleiter, auch während der Runde), das Menü, die
## Spielfigur (Heiße Kartoffel, AvatarSync nur auf Clients), den Flieger und die Seifenkiste an
## einer echten Schanze. Endet mit 0 (alles gut) oder 1.

const RemoteMotion := preload("res://core/remote_motion.gd")
const StateBuffer := preload("res://core/state_buffer.gd")
const NetSyncPanel := preload("res://ui/net_sync_panel.gd")
const AvatarScene := preload("res://core/character/player_avatar.tscn")
const SoapboxGame := preload("res://minigames/seifenkiste/seifenkiste.gd")
const FliegerGame := preload("res://minigames/flieger/flieger.gd")
const MinigameRegistry := preload("res://core/minigame_registry.gd")
## Standard laut Wunsch (Ticket 2099): alle anderen Minispiele ohne Vorhersage
const WANT_EXTRAPOLATION := ["hot_potato", "flieger", "sumo_ring", "mongo_panzer", "kartrennen", "seifenkiste", "rocket_mongos", "kissenschlacht", "piratenschiffe"]
const WANT_HYBRID := ["lasertag", "battle_royale", "liga_der_mongos", "scharfschuetzen", "mongo_mechs", "mongo_fighters"]
const GAME := "kartrennen"
## Simulierter Strom: so oft sendet der Absender (wie Kart), so lange läuft er
const SEND := 0.033
const DURATION := 12.0
const FRAME := 1.0 / 60.0

var _failed := 0
var _checks := 0


func _ready() -> void:
	NetworkManager.mode = NetworkManager.Mode.HOST
	NetworkManager.set("_joined", true)
	get_window().size = Vector2i(1280, 720)
	await get_tree().process_frame
	_players(3)
	_test_rules()
	_test_off_is_legacy()
	_test_modes()
	_test_teleport()
	_test_switch()
	_test_soapbox_jump()
	_test_flieger()
	await _test_requests()
	await _test_panel()
	await _test_avatar()
	await _test_avatar_sync_clients_only()
	RemoteMotion.config = RemoteMotion.defaults()
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


func _players(count: int) -> void:
	NetworkManager.players.clear()
	for id in range(1, count + 1):
		NetworkManager.players[id] = { "name": "Spieler %d" % id, "color": id, "ready": true, "order": id, "cosmetics": {} }


func _configure(game: String, values: Dictionary) -> void:
	var config := RemoteMotion.defaults()
	config[game].merge(values, true)
	RemoteMotion.config = config


## Alles aus (Verhalten vor der Vorhersage), z. B. als Ausgangslage
func _all_off() -> Dictionary:
	var config := RemoteMotion.defaults()
	for id: String in config:
		config[id]["on"] = false
	return config


# --- Regeln ------------------------------------------------------------------------

func _test_rules() -> void:
	RemoteMotion.config = RemoteMotion.defaults()
	var d := RemoteMotion.defaults()
	_check(d.keys() == RemoteMotion.GAMES, "Schalter nicht genau für die Minispiele mit Vorhersage")
	_check(RemoteMotion.GAME_NAMES.size() == RemoteMotion.GAMES.size(), "Namen im Menü fehlen")
	# Standardwerte (Ticket 2099)
	for id: String in WANT_EXTRAPOLATION:
		_check(d.has(id) and d[id]["on"] and d[id]["mode"] == RemoteMotion.Mode.EXTRAPOLATION
				and d[id]["delay"] == RemoteMotion.MODE_DELAY[RemoteMotion.Mode.EXTRAPOLATION],
				"%s: Standard ist nicht Vorausrechnen" % id)
		_check(RemoteMotion.mode_of(id) == RemoteMotion.Mode.EXTRAPOLATION, "%s: Vorausrechnen wirkt nicht" % id)
	for id: String in WANT_HYBRID:
		_check(d.has(id) and d[id]["on"] and d[id]["mode"] == RemoteMotion.Mode.HYBRID
				and d[id]["delay"] == RemoteMotion.MODE_DELAY[RemoteMotion.Mode.HYBRID], "%s: Standard ist nicht Hybrid" % id)
		_check(RemoteMotion.mode_of(id) == RemoteMotion.Mode.HYBRID, "%s: Hybrid wirkt nicht" % id)
	_check(RemoteMotion.GAMES.size() == WANT_EXTRAPOLATION.size() + WANT_HYBRID.size(), "Vorhersage in weiteren Minispielen")
	for id: String in d:
		_check(not d[id]["debug"], "%s: Messwerte standardmäßig an" % id)
	# Alle anderen Minispiele bleiben ohne Vorhersage; jedes mit Vorhersage gibt es wirklich
	var all_ids: Array[String] = []
	for path: String in MinigameRegistry.MINIGAMES:
		all_ids.append(path.get_base_dir().get_file())
	for id: String in RemoteMotion.GAMES:
		_check(all_ids.has(id), "Vorhersage für unbekanntes Minispiel %s" % id)
	for id: String in all_ids:
		if not RemoteMotion.GAMES.has(id):
			_check(RemoteMotion.mode_of(id) == RemoteMotion.Mode.OFF and not RemoteMotion.is_active(id),
					"%s hat ungewollt eine Vorhersage" % id)
	_check(RemoteMotion.default_mode_name("lasertag") == "Hybrid"
			and RemoteMotion.default_mode_name("flieger") == "Extrapolation"
			and RemoteMotion.default_mode_name("sumo_ring") == "Extrapolation"
			and RemoteMotion.default_mode_name("pferderennen") == RemoteMotion.MODE_NAMES[0], "Name des Standards falsch")
	_check(d["hot_potato"].has("raw_server") and not d["hot_potato"]["raw_server"], "Rohwerte nicht standardmäßig aus")
	_check(not d["kartrennen"].has("raw_server"), "Rohwerte-Schalter am Kart")
	_check(RemoteMotion.mode_of("pferderennen") == RemoteMotion.Mode.OFF, "fremdes Minispiel hat einen Modus")
	_check(RemoteMotion.sanitize("quatsch") == d, "Unsinn nicht verworfen")
	var raw := { "kartrennen": { "on": true, "mode": 2, "delay": 9.0, "horizon": "x", "smoothing": NAN, "boese": 1 },
			"seifenkiste": { "mode": 99, "on": 1 }, "fremd": { "on": true } }
	var clean := RemoteMotion.sanitize(raw)
	_check(clean.keys() == RemoteMotion.GAMES, "fremdes Minispiel übernommen")
	_check(clean["kartrennen"]["on"] and clean["kartrennen"]["mode"] == RemoteMotion.Mode.EXTRAPOLATION,
			"gültige Werte nicht übernommen")
	_check(clean["kartrennen"]["delay"] == RemoteMotion.DELAY_RANGE.y, "Verzögerung nicht begrenzt")
	_check(clean["kartrennen"]["horizon"] == d["kartrennen"]["horizon"], "Text als Horizont übernommen")
	_check(clean["kartrennen"]["smoothing"] == d["kartrennen"]["smoothing"], "NaN übernommen")
	_check(not clean["kartrennen"].has("boese"), "unbekannter Schlüssel übernommen")
	_check(clean["seifenkiste"] == d["seifenkiste"], "falsche Typen übernommen")
	var cmd := RemoteMotion.from_cmdline("Hybrid", true, true)
	_check(cmd["kartrennen"]["on"] and cmd["hot_potato"]["mode"] == RemoteMotion.Mode.HYBRID, "--net-sync hybrid wirkt nicht")
	_check(cmd["seifenkiste"]["debug"] and cmd["hot_potato"]["raw_server"], "--net-sync-debug/--potato-raw wirken nicht")
	var off := RemoteMotion.from_cmdline("aus", false, false)
	_check(RemoteMotion.GAMES.all(func(id: String) -> bool: return not off[id]["on"]), "--net-sync aus schaltet nicht alles aus")
	_check(RemoteMotion.from_cmdline("standard", false, false) == d, "--net-sync standard ist nicht der Standard")
	_check(RemoteMotion.from_cmdline("standard", true, false)["lasertag"]["mode"] == RemoteMotion.Mode.HYBRID
			and RemoteMotion.from_cmdline("standard", true, false)["lasertag"]["debug"], "--net-sync-debug ändert den Standard")
	_check(RemoteMotion.sanitize(cmd) == cmd, "Kommandozeilen-Einstellung übersteht die Bereinigung nicht")


# --- Simulierter Paketstrom ----------------------------------------------------------

## Wahre Bahn des Absenders: rund 20 m/s geradeaus mit Schlangenlinien (Kurven wechseln)
func _truth(t: float) -> Vector3:
	return Vector3(t * 20.0, 0.0, sin(t * 1.5) * 8.0)


## Spielt den Strom ab. Gibt { lag, error, jerk } zurück: mittlerer Abstand zur wahren Position
## jetzt (Meter), mittlerer Rückstand laut Messwert, größter Sprung zwischen zwei Bildern über
## das hinaus, was die Bahn selbst hergibt (Ruck, Meter).
func _run(motion: Variant, seed_value: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var packets: Array = [] # [Ankunft, Absenderzeit, Position]
	var t := 0.0
	while t < DURATION:
		if rng.randf() > 0.1: # 10 % gehen verloren
			# Laufzeit 40 ms + bis zu 60 ms Schwankung, alle 3 s ein Schub (Fenster im Hintergrund)
			var transit := 0.04 + rng.randf() * 0.06 + (0.15 if fmod(t, 3.0) < 0.15 else 0.0)
			packets.append([t + transit, t, _truth(t)])
		t += SEND
	packets.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var start := 1000.0 # Ortsuhr = Absenderzeit + start
	var next := 0
	var now := 0.5
	var sum_error := 0.0
	var count := 0
	var last := Vector3.INF
	var jerk := 0.0
	var is_legacy: bool = motion is StateBuffer
	while now < DURATION - 0.2:
		while next < packets.size() and packets[next][0] <= now:
			var p: Array = packets[next]
			if is_legacy:
				motion.push(p[1], p[2], 0.0, null, start + p[0])
			else:
				motion.push(p[1], p[2], 0.0, null, start + p[0])
			next += 1
		var shown: Array = motion.sample(start + now) if is_legacy else motion.sample(FRAME, start + now)
		if not shown.is_empty():
			var pos: Vector3 = shown[0]
			if now > 1.0:
				sum_error += pos.distance_to(_truth(now))
				count += 1
				if last != Vector3.INF:
					# Erlaubt ist, was die Bahn in einem Bild zurücklegt
					jerk = maxf(jerk, ((pos - last) - (_truth(now) - _truth(now - FRAME))).length())
			last = pos
		now += FRAME
	var result := { "error": sum_error / maxf(count, 1), "jerk": jerk }
	if not is_legacy:
		result["lag"] = motion.stats()["lag"]
		result["age"] = motion.stats()["age"]
		result["pred"] = motion.stats()["error"]
	return result


## „Aus“ zeigt genau, was der alte StateBuffer zeigt (gleiche Pakete, gleiche Uhr).
func _test_off_is_legacy() -> void:
	RemoteMotion.config = _all_off()
	var motion := RemoteMotion.new(GAME)
	var legacy := StateBuffer.new()
	var same := true
	for i in 60:
		var time := i * SEND
		var pos := _truth(time)
		var data := [i]
		var now := 100.0 + time + 0.04 + 0.03 * sin(i * 1.7) # Laufzeit schwankt
		motion.push(time, pos, float(i) * 0.01, data, now)
		legacy.push(time, pos, float(i) * 0.01, data, now)
		var a := motion.sample(FRAME, now + 0.01)
		var b := legacy.sample(now + 0.01)
		same = same and a.size() == 3 and (a[0] as Vector3).is_equal_approx(b[0]) \
				and is_equal_approx(a[1], b[1]) and a[2] == b[2]
	_check(same, "„Aus“ zeigt nicht dasselbe wie der alte StateBuffer")


func _test_modes() -> void:
	RemoteMotion.config = _all_off()
	var legacy := _run(StateBuffer.new(), 7)
	var off := _run(RemoteMotion.new(GAME), 7)
	_check(absf(off["error"] - legacy["error"]) < 0.05, "„Aus“ weicht im Strom vom alten Puffer ab (%.3f / %.3f)" % [off["error"], legacy["error"]])
	var results := {}
	for mode in [RemoteMotion.Mode.INTERPOLATION, RemoteMotion.Mode.EXTRAPOLATION, RemoteMotion.Mode.HYBRID]:
		_configure(GAME, { "on": true, "mode": mode, "delay": RemoteMotion.MODE_DELAY[mode] })
		results[mode] = _run(RemoteMotion.new(GAME), 7)
	_configure(GAME, { "on": true, "mode": RemoteMotion.Mode.HYBRID, "smoothing": 0.0 })
	var hard := _run(RemoteMotion.new(GAME), 7)
	var interp: Dictionary = results[RemoteMotion.Mode.INTERPOLATION]
	var extra: Dictionary = results[RemoteMotion.Mode.EXTRAPOLATION]
	var hybrid: Dictionary = results[RemoteMotion.Mode.HYBRID]
	var lines := ["Strom ~20 m/s, 40–100 ms Laufzeit, 10 % Verlust: Abstand zur Wahrheit / Ruck / Rückstand / Korrektur",
			"  alt      %.2f m / %.2f m" % [legacy["error"], legacy["jerk"]],
			"  aus      %.2f m / %.2f m / %d ms / %.2f m" % [off["error"], off["jerk"], off["lag"] * 1000, off["pred"]]]
	for mode: int in results:
		var r: Dictionary = results[mode]
		lines.append("  %-8s %.2f m / %.2f m / %d ms / %.2f m" % [RemoteMotion.MODE_KEYS[mode].left(8), r["error"], r["jerk"], r["lag"] * 1000, r["pred"]])
	lines.append("  hybrid ohne Glättung %.2f m / %.2f m" % [hard["error"], hard["jerk"]])
	print("\n".join(lines))
	# Interpolation hängt um die Verzögerung hinterher, rechnet aber nie
	_check(absf(interp["lag"] - 0.12) < 0.04, "Interpolation: Rückstand %.3f s statt ~0,12 s" % interp["lag"])
	# Vorausrechnen bringt die Figur näher an die Wahrheit
	_check(extra["error"] < interp["error"] * 0.7, "Extrapolation nicht näher an der Wahrheit als Interpolation")
	_check(hybrid["error"] < interp["error"], "Hybrid nicht näher an der Wahrheit als Interpolation")
	_check(extra["lag"] < 0.03 and hybrid["lag"] < interp["lag"], "Vorausrechnen verringert den Rückstand nicht")
	# Ohne Puffer korrigiert die Extrapolation öfter als die Interpolation
	_check(extra["pred"] > interp["pred"], "Korrektur-Messwert unterscheidet die Modi nicht")
	# Glättung nimmt den Ruck
	_check(hybrid["jerk"] < hard["jerk"], "Glättung verringert den Ruck nicht (%.2f / %.2f)" % [hybrid["jerk"], hard["jerk"]])
	_check(hybrid["jerk"] < 0.5, "Hybrid ruckt um %.2f m" % hybrid["jerk"])


## Live umschalten (aus -> Extrapolation): kein Sprung, sondern Überblenden.
func _test_switch() -> void:
	RemoteMotion.config = _all_off()
	var motion := RemoteMotion.new(GAME)
	var start := 100.0
	var last := Vector3.INF
	var worst := 0.0
	for i in 120:
		var now := start + i * FRAME
		if i % 2 == 0:
			var time := i * FRAME
			motion.push(time, _truth(time), 0.0, null, now + 0.05)
		if i == 60:
			_configure(GAME, { "on": true, "mode": RemoteMotion.Mode.EXTRAPOLATION, "delay": 0.0 })
		var shown := motion.sample(FRAME, now + 0.05)
		if last != Vector3.INF and i > 10:
			worst = maxf(worst, ((shown[0] as Vector3) - last - (_truth(i * FRAME) - _truth((i - 1) * FRAME))).length())
		last = shown[0]
	_check(worst < 0.6, "Umschalten springt um %.2f m (ohne Überblenden ~2,4 m)" % worst)
	RemoteMotion.config = RemoteMotion.defaults()


## Ein Sprung (Respawn) wird nicht geglättet und nicht durchflogen.
func _test_teleport() -> void:
	for mode in [RemoteMotion.Mode.INTERPOLATION, RemoteMotion.Mode.EXTRAPOLATION, RemoteMotion.Mode.HYBRID]:
		_configure(GAME, { "on": true, "mode": mode, "delay": RemoteMotion.MODE_DELAY[mode] })
		var motion := RemoteMotion.new(GAME, 8.0)
		var now := 100.0
		for i in 20:
			motion.push(i * SEND, Vector3(i * SEND * 10.0, 0, 0), 0.0, null, now + i * SEND)
		var far := Vector3(500, 0, 0)
		for i in range(20, 30):
			motion.push(i * SEND, far, 0.0, null, now + i * SEND)
		var shown := motion.sample(FRAME, now + 30 * SEND + 0.2)
		_check((shown[0] as Vector3).distance_to(far) < 0.5,
				"%s: nach dem Sprung nicht am Ziel (%s)" % [RemoteMotion.MODE_KEYS[mode], shown[0]])


# --- Server, Menü ------------------------------------------------------------------

func _test_requests() -> void:
	RemoteMotion.config = RemoteMotion.defaults()
	var wish := RemoteMotion.defaults()
	wish["hot_potato"]["on"] = true
	wish["hot_potato"]["raw_server"] = true
	wish["kartrennen"]["on"] = false # der Spielleiter darf auch ausschalten
	GameManager._server_set_net_sync(2, wish)
	_check(RemoteMotion.config == RemoteMotion.defaults(), "Mitspieler darf Netz-Sync einstellen")
	GameManager.phase = GameManager.Phase.PLAYING
	GameManager.request_set_net_sync(wish)
	_check(RemoteMotion.config == wish, "Spielleiter kann während der Runde nicht einstellen")
	_check(RemoteMotion.is_active("hot_potato") and not RemoteMotion.is_active("kartrennen"), "falsches Minispiel geschaltet")
	_check(GameManager._get_state()["net_sync"] == wish, "Einstellung fehlt im Zustand für Nachzügler")
	await get_tree().create_timer(0.1).timeout
	var state := GameManager._get_state()
	state["net_sync"] = RemoteMotion.defaults()
	var changed := [false]
	GameManager.net_sync_changed.connect(func() -> void: changed[0] = true, CONNECT_ONE_SHOT)
	GameManager._apply_net_sync(state["net_sync"])
	_check(changed[0] and RemoteMotion.config == RemoteMotion.defaults(), "Zustand vom Server nicht übernommen")
	GameManager.phase = GameManager.Phase.LOBBY
	await get_tree().create_timer(0.1).timeout


func _test_panel() -> void:
	# Standard: Menü zeigt ihn; „Standard“ stellt ihn nach einer Änderung wieder her
	RemoteMotion.config = RemoteMotion.defaults()
	GameManager.minigame_id = "scharfschuetzen"
	var panel := NetSyncPanel.new()
	add_child(panel)
	await get_tree().process_frame
	_check(panel._game == "scharfschuetzen", "Scharfschützen nicht vorgewählt")
	_check(panel._default_label.text == "Hybrid" and panel._on.button_pressed
			and panel._mode.get_item_id(panel._mode.selected) == RemoteMotion.Mode.HYBRID, "Menü zeigt den Standard (Hybrid) nicht")
	_check(_find_text(panel, "Netz-Sync") and not _find_text(panel, "(Test)"), "Menütitel falsch")
	panel._on.button_pressed = false
	await get_tree().create_timer(0.3).timeout
	_check(not RemoteMotion.is_active("scharfschuetzen"), "Ausschalten wirkt nicht")
	_find_button(panel, "Standard").pressed.emit()
	await get_tree().create_timer(0.3).timeout
	_check(RemoteMotion.mode_of("scharfschuetzen") == RemoteMotion.Mode.HYBRID, "„Standard“ stellt Hybrid nicht wieder her")
	panel._game_select.select(RemoteMotion.GAMES.find("flieger"))
	panel._game_select.item_selected.emit(panel._game_select.selected)
	await get_tree().process_frame
	_check(panel._default_label.text == "Extrapolation", "Standard des Fliegers nicht gezeigt")
	panel._close()
	await get_tree().process_frame
	# Ab hier wie im Testbau: Seifenkiste von „aus“ an einschalten
	RemoteMotion.config = _all_off()
	GameManager.minigame_id = "seifenkiste"
	panel = NetSyncPanel.new()
	add_child(panel)
	await get_tree().process_frame
	_check(panel._game == "seifenkiste", "laufendes Minispiel nicht vorgewählt")
	_check(not panel._on.disabled and not panel._raw.visible, "Menü für Seifenkiste falsch")
	_check(not panel._sliders["delay"][0].editable, "Regler bedienbar, obwohl aus")
	panel._on.button_pressed = true
	await get_tree().create_timer(0.3).timeout
	_check(RemoteMotion.is_active("seifenkiste"), "Schalter „An“ wirkt nicht")
	panel._mode.select(panel._mode.get_item_index(RemoteMotion.Mode.EXTRAPOLATION))
	panel._mode.item_selected.emit(panel._mode.selected)
	await get_tree().create_timer(0.3).timeout
	_check(RemoteMotion.mode_of("seifenkiste") == RemoteMotion.Mode.EXTRAPOLATION, "Modus wirkt nicht")
	_check(RemoteMotion.config["seifenkiste"]["delay"] == RemoteMotion.MODE_DELAY[RemoteMotion.Mode.EXTRAPOLATION],
			"Verzögerung nicht zum Modus vorgeschlagen")
	panel._sliders["horizon"][0].value = 0.4
	await get_tree().create_timer(0.3).timeout
	_check(is_equal_approx(RemoteMotion.config["seifenkiste"]["horizon"], 0.4), "Regler wirkt nicht")
	panel._game_select.select(2)
	panel._game_select.item_selected.emit(2)
	await get_tree().process_frame
	_check(panel._raw.visible and not panel._on.button_pressed, "Heiße Kartoffel: Rohwerte fehlen oder falscher Stand")
	_check(panel._default_label.text == "Extrapolation", "Standard der Heißen Kartoffel nicht gezeigt")
	panel._raw.button_pressed = true
	await get_tree().create_timer(0.3).timeout
	_check(RemoteMotion.config["hot_potato"]["raw_server"] and RemoteMotion.is_active("seifenkiste"),
			"Rohwerte wirken nicht oder Seifenkiste verloren")
	# Mitspieler: nur ansehen
	NetworkManager.players[2]["order"] = 0
	NetworkManager.players_changed.emit()
	_check(panel._on.disabled and panel._raw.disabled and not panel._sliders["delay"][0].editable,
			"Mitspieler kann das Menü bedienen")
	NetworkManager.players[2]["order"] = 2
	NetworkManager.players_changed.emit()
	panel._close()
	GameManager.minigame_id = ""
	await get_tree().process_frame


## Spielfigur (Heiße Kartoffel): Aus = eigener Puffer wie bisher, an = RemoteMotion.
func _test_avatar() -> void:
	RemoteMotion.config = _all_off()
	var avatar: PlayerAvatar = AvatarScene.instantiate()
	add_child(avatar)
	avatar.setup(2, false, 0.0)
	avatar.remote_motion = RemoteMotion.new("hot_potato", 6.0)
	var t0 := RemoteMotion.clock()
	for i in 10:
		avatar.apply_remote(Vector3(i * 0.3, 0, 0), 0.0, "run", t0 - 0.5 + i * 0.05)
	await _clock_reaches(t0 + 0.2)
	_check(not avatar.remote_motion.is_empty() and avatar._snapshots.size() > 0, "Figur füllt nicht beide Puffer")
	var old_pos := avatar.global_position
	_configure("hot_potato", { "on": true, "mode": RemoteMotion.Mode.EXTRAPOLATION, "delay": 0.0, "smoothing": 0.0 })
	await _clock_reaches(RemoteMotion.clock() + 0.1)
	var expected: Array = avatar.remote_motion.sample(0.0)
	_check(avatar.global_position.distance_to(expected[0]) < 0.05, "Figur folgt nicht RemoteMotion")
	_check(avatar.anim == "run", "Animation geht verloren")
	_check(old_pos.distance_to(Vector3(2.7, 0, 0)) < 0.1, "Aus: Figur steht nicht am letzten Zustand (%s)" % old_pos)
	avatar.queue_free()
	# Server misst roh: neueste gemeldete Position, nicht die angezeigte
	var sync := AvatarSync.new()
	add_child(sync)
	var ids: Array[int] = [2]
	var positions: Array[Vector3] = [Vector3.ZERO]
	var facings: Array[float] = [0.0]
	sync.spawn(ids, positions, facings)
	sync._store_state(2, Vector3(5, 0, 0), 0.0, "run", 1.0)
	_check(sync.get_raw_position(2) == Vector3(5, 0, 0), "Rohwert falsch")
	_check(sync.get_avatar(2).global_position != Vector3(5, 0, 0), "Figur springt ungepuffert (Test sinnlos)")
	sync.queue_free()
	RemoteMotion.config = RemoteMotion.defaults()


## Wartet, bis die Uhr der Netz-Zustände so weit ist und die Figuren danach einmal nachgezogen sind. Kein create_timer: Der
## zählt die Dauer des vorigen Bilds mit und ist nach einem Hänger zu früh fertig, während die Figur nach dieser Uhr läuft.
func _clock_reaches(time: float) -> void:
	while RemoteMotion.clock() < time:
		await get_tree().process_frame
	for i in 2: # physics_frame kommt vor dem Schritt der Figuren
		await get_tree().physics_frame


func _find_text(node: Node, text: String) -> bool:
	if node is Label and (node as Label).text.contains(text):
		return true
	for child in node.get_children():
		if _find_text(child, text):
			return true
	return false


func _find_button(node: Node, text: String) -> Button:
	if node is Button and (node as Button).text == text:
		return node
	for child in node.get_children():
		var found := _find_button(child, text)
		if found:
			return found
	return null


## AvatarSync.use_remote_motion (Lasertag, Royale, Liga, Scharfschützen): nur auf Clients. Auf dem
## Server (auch Host) bleiben die Figuren beim alten Puffer, weil dort Treffer geprüft werden.
func _test_avatar_sync_clients_only() -> void:
	RemoteMotion.config = RemoteMotion.defaults()
	var ids: Array[int] = [1, 2, 3]
	var positions: Array[Vector3] = [Vector3.ZERO, Vector3(3, 0, 0), Vector3(6, 0, 0)]
	var facings: Array[float] = [0.0, 0.0, 0.0]
	var server_sync := AvatarSync.new()
	add_child(server_sync)
	server_sync.spawn(ids, positions, facings)
	server_sync.use_remote_motion("lasertag")
	_check(server_sync.avatars.values().all(func(a: PlayerAvatar) -> bool: return a.remote_motion == null),
			"Server (Host) spielt Figuren mit Vorhersage ab, Trefferprüfung würde sich ändern")
	server_sync.queue_free()
	NetworkManager.mode = NetworkManager.Mode.CLIENT
	var client_sync := AvatarSync.new()
	add_child(client_sync)
	client_sync.spawn(ids, positions, facings)
	client_sync.use_remote_motion("lasertag")
	var remote := 0
	for id: int in client_sync.avatars:
		var avatar: PlayerAvatar = client_sync.avatars[id]
		if avatar.is_local:
			_check(avatar.remote_motion == null, "eigene Figur bekommt eine Vorhersage")
		elif avatar.remote_motion and avatar.remote_motion.game_id == "lasertag":
			remote += 1
	_check(remote == 2, "Client: fremde Figuren ohne Vorhersage (%d)" % remote)
	# Hybrid wirkt an der Figur: sie folgt RemoteMotion, nicht dem alten Puffer
	var avatar: PlayerAvatar = client_sync.get_avatar(2)
	var t0 := RemoteMotion.clock()
	for i in 10:
		avatar.apply_remote(Vector3(3 + i * 0.3, 0, 0), 0.0, "run", t0 - 0.5 + i * 0.05)
	await get_tree().create_timer(0.1).timeout
	_check(avatar.global_position.distance_to(avatar.remote_motion._last_out[0]) < 0.05, "Figur folgt nicht der Vorhersage")
	client_sync.remove(3)
	_check(not client_sync._sync_debug._motions.has(3), "Messwerte eines Gegangenen bleiben")
	client_sync.queue_free()
	# Sumo-Ring: gleiches Muster, Standard Extrapolation, nur auf Clients
	_check(RemoteMotion.mode_of("sumo_ring") == RemoteMotion.Mode.EXTRAPOLATION, "Sumo: Standard ist nicht Extrapolation")
	var sumo_sync := AvatarSync.new()
	add_child(sumo_sync)
	sumo_sync.spawn(ids, positions, facings)
	sumo_sync.use_remote_motion("sumo_ring")
	var sumo_remote := 0
	for id: int in sumo_sync.avatars:
		var a: PlayerAvatar = sumo_sync.avatars[id]
		if a.is_local:
			_check(a.remote_motion == null, "Sumo: eigene Figur bekommt eine Vorhersage")
		elif a.remote_motion and a.remote_motion.game_id == "sumo_ring":
			sumo_remote += 1
	_check(sumo_remote == 2, "Sumo, Client: fremde Figuren ohne Vorhersage (%d)" % sumo_remote)
	sumo_sync.queue_free()
	NetworkManager.mode = NetworkManager.Mode.HOST
	var sumo_server := AvatarSync.new()
	add_child(sumo_server)
	sumo_server.spawn(ids, positions, facings)
	sumo_server.use_remote_motion("sumo_ring")
	_check(sumo_server.avatars.values().all(func(a: PlayerAvatar) -> bool: return a.remote_motion == null),
			"Sumo: Server (Host) spielt Figuren mit Vorhersage ab")
	sumo_server.queue_free()
	NetworkManager.mode = NetworkManager.Mode.CLIENT
	NetworkManager.mode = NetworkManager.Mode.HOST
	await get_tree().process_frame


## Flieger: gemeldete Zustände (mit Uhr des Piloten) gehen in den Netz-Sync-Puffer, der Startplatz
## eines Durchgangs nicht; der Server rechnet weiter mit _net.
func _test_flieger() -> void:
	RemoteMotion.config = RemoteMotion.defaults()
	var game: Node = FliegerGame.new()
	var rot := Quaternion.IDENTITY
	game._store_state(2, Vector3(0, 100, 0), rot, 40.0, 0.5, false) # Startplatz
	_check(not game._motions.has(2), "Startplatz im Netz-Sync-Puffer")
	for i in 6:
		game._store_state(2, Vector3(0, 100, -i * 2.0), rot, 40.0, 0.5, false, 10.0 + i * 0.05)
	_check(game._motions.has(2) and not game._motions[2].is_empty(), "Flieger füllt den Netz-Sync-Puffer nicht")
	_check(game._net[2]["pos"] == Vector3(0, 100, -10), "Server-Zustand (_net) nicht der gemeldete")
	_check(game._pack_states()[2].size() == 6, "Uhr des Piloten wird nicht weitergegeben")
	var newest: Array = game._motions[2].newest()
	_check(absf(float(newest[2])) < 0.01 and newest[3][0] == rot, "Gier oder Lage falsch im Puffer")
	game._on_player_left(2)
	_check(not game._motions.has(2), "Puffer bleibt nach dem Verlassen")
	game.free()


## Seifenkiste an einer echten Schanze, Vorausrechnen: Die gezeigte Kiste bleibt auf ihrer Bahn
## (vorher schoss sie über die Bahn hinaus und sackte hinter der Kante ab, bis ~0,4 m).
func _test_soapbox_jump() -> void:
	var results := {}
	for variant in ["aus", "gerade", "neu"]:
		var worst := 0.0
		for seed_value in 12:
			worst = maxf(worst, _soapbox_run(variant, seed_value))
		results[variant] = worst
	print("Seifenkiste an der Schanze, größte Abweichung von der Bahn: aus %.2f m, geradeaus %.2f m, mit Bahnhöhe %.2f m"
			% [results["aus"], results["gerade"], results["neu"]])
	_check(results["neu"] < 0.2, "Kiste weicht an der Schanze um %.2f m von der Bahn ab" % results["neu"])
	_check(results["neu"] < results["gerade"] * 0.6, "Bahnhöhe hilft an der Schanze nicht")
	_check(results["neu"] <= results["aus"] + 0.03, "Vorausrechnen an der Schanze schlechter als aus")
	RemoteMotion.config = RemoteMotion.defaults()


func _soapbox_run(variant: String, seed_value: int) -> float:
	var config := RemoteMotion.defaults()
	if variant == "aus":
		config["seifenkiste"]["on"] = false
	RemoteMotion.config = config
	var game: Node = SoapboxGame.new()
	var track: RefCounted = game._track
	var lip: float = track.jump_s[0] + track.KICK_LEN
	# Wahre Fahrt auf der Mittellinie, Höhe wie in seifenkiste.gd (_physics_process)
	var speed := 24.0
	var s: float = lip - 30.0
	var y: float = track.height(s)
	var vy := 0.0
	var air := false
	var last_s := s
	var truth: Array = [] # [Zeit, s, Position, vy, in der Luft]
	var t := 0.0
	while s < lip + 45.0:
		s += speed * FRAME
		var ground: float = track.height(s)
		if air:
			vy -= SoapboxGame.AIR_GRAVITY * FRAME
			y += vy * FRAME
			if y <= ground:
				y = ground
				air = false
		elif s > last_s and track.kicker(last_s) > track.KICK_HEIGHT * 0.5 and track.kicker(s) == 0.0:
			air = true
			vy = maxf(vy, 0.0) + speed * SoapboxGame.LAUNCH_FACTOR
			y = maxf(y, ground) + vy * FRAME
		else:
			vy = (ground - y) / FRAME
			y = ground
		last_s = s
		t += FRAME
		var p2 := _center(track, s)
		truth.append([t, s, Vector3(p2.x, y, p2.y), vy, air])
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var packets: Array = []
	for k in range(0, truth.size(), 2): # ~33 ms wie SEND_INTERVAL
		if rng.randf() > 0.1:
			packets.append([truth[k][0] + 0.04 + rng.randf() * 0.06, truth[k]])
	packets.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	game._buffers[2] = RemoteMotion.new("seifenkiste", 10.0)
	var motion: RemoteMotion = game._buffers[2]
	var next := 0
	var now := 0.3
	var worst := 0.0
	var hint := -1
	while now < t - 0.2:
		while next < packets.size() and packets[next][0] <= now:
			var st: Array = packets[next][1]
			motion.push(st[0], st[2], 0.0, [speed, 0.0, 0.0, st[3], 1.0 if st[4] else 0.0], 1000.0 + packets[next][0])
			next += 1
		var shown := motion.sample(FRAME, 1000.0 + now)
		if not shown.is_empty():
			var pos: Vector3 = shown[0]
			var p2 := Vector2(pos.x, pos.z)
			hint = track.nearest(p2, hint)
			var ss: float = track.s_at(p2, hint)
			var shown_y: float
			if variant == "neu":
				shown_y = game._remote_height(2, p2, ss, hint, FRAME)
			else:
				shown_y = maxf(pos.y, track.height(ss)) # bisher: nur nicht in die Bahn tauchen
			if ss > lip - 15.0 and ss < lip + 35.0:
				worst = maxf(worst, absf(shown_y - _truth_height(truth, ss)))
		now += FRAME
	game.free()
	return worst


static func _center(track: RefCounted, s: float) -> Vector2:
	var i: int = clampi(track.cum.bsearch(s) - 1, 0, track.points.size() - 1)
	return track.points[i] + track.tangents[i] * (s - track.cum[i])


static func _truth_height(truth: Array, s: float) -> float:
	for i in range(1, truth.size()):
		if float(truth[i][1]) >= s:
			var a: Array = truth[i - 1]
			var b: Array = truth[i]
			return lerpf(a[2].y, b[2].y, (s - float(a[1])) / maxf(float(b[1]) - float(a[1]), 0.0001))
	return truth[-1][2].y
