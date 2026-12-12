extends Node
## Test des Netz-Sync-Testbaus (Ticket 1997) ohne Fenster (als Szene, weil GameManager und
## Menü die Autoloads brauchen):
##   godot --headless --path . res://tools/net_sync_test.tscn
## Prüft die Regeln (Standard aus, Bereinigung), dass „Aus“ genau der alte StateBuffer ist, was
## die Modi an einem simulierten Paketstrom (Laufzeit schwankt, Pakete fehlen) bewirken, die
## Verteilung durch den Server (nur der Spielleiter, auch während der Runde), das Menü und die
## Spielfigur der Heißen Kartoffel. Endet mit 0 (alles gut) oder 1.

const RemoteMotion := preload("res://core/remote_motion.gd")
const StateBuffer := preload("res://core/state_buffer.gd")
const NetSyncPanel := preload("res://ui/net_sync_panel.gd")
const AvatarScene := preload("res://core/character/player_avatar.tscn")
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
	await _test_requests()
	await _test_panel()
	await _test_avatar()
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


# --- Regeln ------------------------------------------------------------------------

func _test_rules() -> void:
	var d := RemoteMotion.defaults()
	_check(d.keys() == RemoteMotion.GAMES, "nicht genau die Problem-Minispiele")
	for id: String in RemoteMotion.GAMES:
		_check(not d[id]["on"] and not d[id]["debug"], "%s ist nicht standardmäßig aus" % id)
		_check(not RemoteMotion.is_active(id), "%s aktiv ohne Einstellung" % id)
	_check(d["hot_potato"].has("raw_server") and not d["hot_potato"]["raw_server"], "Rohwerte nicht standardmäßig aus")
	_check(not d["kartrennen"].has("raw_server"), "Rohwerte-Schalter am Kart")
	_check(RemoteMotion.mode_of("sumo_ring") == RemoteMotion.Mode.OFF, "fremdes Minispiel hat einen Modus")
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
	_check(not RemoteMotion.from_cmdline("aus", false, false)["kartrennen"]["on"], "--net-sync aus schaltet ein")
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
	RemoteMotion.config = RemoteMotion.defaults()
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
	RemoteMotion.config = RemoteMotion.defaults()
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
	RemoteMotion.config = RemoteMotion.defaults()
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
	RemoteMotion.config = RemoteMotion.defaults()
	GameManager.minigame_id = "seifenkiste"
	var panel := NetSyncPanel.new()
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
	RemoteMotion.config = RemoteMotion.defaults()
	var avatar: PlayerAvatar = AvatarScene.instantiate()
	add_child(avatar)
	avatar.setup(2, false, 0.0)
	avatar.remote_motion = RemoteMotion.new("hot_potato", 6.0)
	var t0 := RemoteMotion.clock()
	for i in 10:
		avatar.apply_remote(Vector3(i * 0.3, 0, 0), 0.0, "run", t0 - 0.5 + i * 0.05)
	await get_tree().create_timer(0.2).timeout
	_check(not avatar.remote_motion.is_empty() and avatar._snapshots.size() > 0, "Figur füllt nicht beide Puffer")
	var old_pos := avatar.global_position
	_configure("hot_potato", { "on": true, "mode": RemoteMotion.Mode.EXTRAPOLATION, "delay": 0.0, "smoothing": 0.0 })
	await get_tree().create_timer(0.1).timeout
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
