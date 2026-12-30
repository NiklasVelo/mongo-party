extends Node
## Test von Spind und Lobby-Aufstellung ohne Fenster (als Szene, weil das Spiel die Autoloads braucht):
##   godot --headless --path . res://tools/spind_lobby_test.tscn
## - Spind (in der Reiterleiste): Das Fenster und alle Knöpfe liegen in jedem Reiter ganz im Bild und
##   keiner überdeckt einen anderen, von 1280×720 bis 32:9, mit wenig und mit allem freigeschaltet, mit
##   dreistelligen Zählern, englischen Namen und zwei Reitern mehr; die Figur überdeckt nichts.
##   Häkchen, Schloss und Seltenheit liegen ganz in ihrer Karte.
##   Geprüft wird mit dem Aussehen des Spiels (PartyTheme): main.gd lässt es ohne Fenster weg, und
##   genau dessen breitere Knöpfe hatten in 3.4.0 den letzten Reiter aus dem Bild geschoben.
## - Spind: Listen nach Seltenheit (seltenste oben, in einer Stufe nach Name), auch bei den Emotes.
## - Aufstellung der Lobby: Farbe und Name folgen jeder Änderung, auch über den Stand vom Server
##   und für später Beitretende; frei gewordene Plätze richten den nächsten Spieler neu ein.
## - Server: Zwei Kosmetik-Wünsche kurz hintereinander, der zweite gilt (wird nachgeholt).
## Endet mit 0 (alles gut) oder 1.

const Wardrobe := preload("res://ui/wardrobe.gd")
const HubBar := preload("res://ui/hub_bar.gd")
const Cosmetic := preload("res://core/cosmetics/cosmetic.gd")
const CosmeticRegistry := preload("res://core/cosmetics/cosmetic_registry.gd")
const CosmeticStats := preload("res://core/cosmetics/cosmetic_stats.gd")
const EmoteRegistry := preload("res://core/emotes/emote_registry.gd")
const Unlockable := preload("res://core/unlockable.gd")
const PlayerColors := preload("res://core/player_colors.gd")
const ME := 1
## Fenstergrößen: 16:9, randlos mit 1082 Zeilen, 16:10, 4:3, 21:9, 32:9 (Oberfläche dazu: _canvas)
const WINDOWS: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1366, 768), Vector2i(1600, 900), Vector2i(1920, 1080),
		Vector2i(1920, 1082), Vector2i(2560, 1440), Vector2i(1280, 800), Vector2i(1920, 1200), Vector2i(1024, 768),
		Vector2i(3440, 1440), Vector2i(3840, 1080)]
## Namen der Reiter auf Englisch (das Spiel ist bisher nur deutsch; die Leiste soll beides vertragen)
const ENGLISH := { "hair": "Hair & Hats", "face": "Face", "beard": "Beards", "body": "Clothing", "feet": "Shoes",
		"kart": "Cars", "plane": "Planes", "emote": "Emotes" }

var _failed := 0
var _checks := 0
var _badges := 0


func _ready() -> void:
	PartyTheme.install()
	get_tree().node_added.connect(PartyTheme.on_node_added)
	NetworkManager.mode = NetworkManager.Mode.HOST
	NetworkManager.set("_joined", true)
	NetworkManager.players[ME] = _player("Alexandra Mey 01", 0, 0)
	CosmeticProgress._persistent = false
	CosmeticProgress._data = CosmeticStats.normalize(null)
	await _test_layout("Startstand")
	_check(_badges > 0, "Kein Häkchen oder Schloss geprüft")
	for cosmetic in CosmeticRegistry.all():
		CosmeticProgress._data["unlocked"].append(cosmetic.id)
	for emote in EmoteRegistry.all():
		CosmeticProgress._data["unlocked"].append(emote.id)
	await _test_layout("alles frei")
	await _test_layout("dreistellig", Cosmetic.SLOT_NAMES.merged({ "emote": "Emotes" }))
	await _test_layout("dreistellig, englisch", ENGLISH)
	await _test_layout("dreistellig, zwei Reiter mehr", Cosmetic.SLOT_NAMES.merged({ "emote": "Emotes" }), 2)
	await _test_order()
	CosmeticProgress._data["unlocked"].assign(CosmeticStats.start_progress()["unlocked"])
	await _test_order()
	await _test_lineup()
	await _test_late_cosmetics()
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


func _player(player_name: String, color: int, order: int) -> Dictionary:
	return { "name": player_name, "color": color, "ready": false, "order": order, "cosmetics": {} }


## Spind wie in der Lobby (Reiterleiste, Seite „spind“) in einem Bereich der Größe der Oberfläche.
func _open_spind(area: Vector2) -> Array:
	var root := Control.new()
	add_child(root)
	root.size = area
	var bar := HubBar.new("Lobby", "Verlassen")
	root.add_child(bar)
	await _frames(1)
	bar.select("spind")
	await _frames(4)
	return [root, bar.page()]


## Größe der Oberfläche in einem Fenster (project.godot: canvas_items, 1280×720, „expand“).
func _canvas(window: Vector2i) -> Vector2:
	return Vector2(window) / minf(window.x / 1280.0, window.y / 720.0)


## names: Reiter -> Name, der mit dreistelligem Zähler statt des echten Textes dasteht (leer = echte Texte);
## more: so viele zusätzliche Reiter.
func _test_layout(stage: String, names := {}, more := 0) -> void:
	for window in WINDOWS:
		var area := _canvas(window)
		var opened := await _open_spind(area)
		var wardrobe: Control = opened[1]
		for i in more:
			var extra: Button = wardrobe._tabs["hair"].duplicate(0)
			extra.text = "Neuer Reiter  888/888"
			wardrobe._tabs["hair"].get_parent().add_child(extra)
		var panel: Control = wardrobe.find_child("*PanelContainer*", false, false)
		# Auftritt abwarten: Das Fenster wächst dabei noch
		var limit := Time.get_ticks_msec() + 3000
		while (panel.scale != Vector2.ONE or panel.modulate.a < 1.0) and Time.get_ticks_msec() < limit:
			await _frames(1)
		var screen := Rect2(Vector2.ZERO, area).grow(0.01)
		for slot: String in wardrobe._tabs:
			var where := "%s, %d×%d, Reiter %s" % [stage, window.x, window.y, slot]
			wardrobe._tabs[slot].button_pressed = true
			wardrobe._show_slot(slot)
			for other: String in names:
				wardrobe._tabs[other].text = "%s  888/888" % names[other]
			await _frames(3)
			_check_page(wardrobe, panel, screen, where)
			var preview: Rect2 = wardrobe._preview_view.get_global_rect()
			if area.x >= 1600.0 and names.is_empty():
				_check(preview.size.x >= wardrobe.PREVIEW_WIDTH, "Figur auf breitem Bild verkleinert (%s)" % where)
		opened[0].queue_free()
		await _frames(1)


## Fenster, Liste, Figur und jeder sichtbare Knopf außerhalb der Liste: ganz im Bild, breit genug für den
## Text und ohne Überdeckung. Die Karten in der Liste müssen in der Breite passen (nach unten rollt sie).
func _check_page(wardrobe: Control, panel: Control, screen: Rect2, where: String) -> void:
	_check(screen.encloses(panel.get_global_rect()), "Spind ragt aus dem Bild (%s): %s" % [where, panel.get_global_rect()])
	var scroll: Rect2 = wardrobe._scroll.get_global_rect()
	_check(screen.encloses(scroll), "Liste ragt aus dem Bild (%s): %s" % [where, scroll])
	_check(scroll.size.y >= 172.0, "Liste zu niedrig für eine Karte (%s): %d" % [where, scroll.size.y])
	var preview: Rect2 = wardrobe._preview_view.get_global_rect()
	_check(screen.encloses(preview), "Figur ragt aus dem Bild (%s): %s" % [where, preview])
	_check(preview.size.x >= wardrobe.PREVIEW_MIN_WIDTH, "Figur zu schmal (%s): %d" % [where, preview.size.x])
	var others: Array[Rect2] = [scroll, preview]
	for button: Button in panel.find_children("*", "Button", true, false):
		if not button.is_visible_in_tree():
			continue
		var rect := button.get_global_rect()
		if wardrobe._scroll.is_ancestor_of(button):
			_check(rect.position.x >= scroll.position.x and rect.end.x <= scroll.end.x,
					"Karte ragt seitlich aus der Liste (%s): %s" % [where, rect])
			for mark: Control in button.get_children(): # Häkchen, Schloss, Seltenheit
				_check(rect.grow(0.01).encloses(mark.get_global_rect()), "Zeichen ragt aus der Karte (%s): %s in %s" % [where, mark.get_global_rect(), rect])
				if mark is Wardrobe.Badge:
					_badges += 1
					_check(mark.size == Vector2(28, 28) and is_equal_approx(rect.end.x - mark.get_global_rect().end.x, 8.0),
							"Häkchen oder Schloss sitzt nicht oben rechts (%s): %s in %s" % [where, mark.get_global_rect(), rect])
			continue
		var what := "„%s“" % button.text.replace("\n", " ") if button.text else "Farbknopf"
		_check(screen.encloses(rect), "%s ragt aus dem Bild (%s): %s" % [what, where, rect])
		_check(rect.size.x + 0.5 >= button.get_combined_minimum_size().x, "%s zu schmal (%s)" % [what, where])
		_check(not others.any(func(other: Rect2) -> bool: return other.intersects(rect)), "%s überdeckt etwas (%s): %s" % [what, where, rect])
		others.append(rect)


## Jede Liste (Kosmetik je Platz, Emotes): Abschnitte nach Seltenheit absteigend, in einer Stufe nach Name.
func _test_order() -> void:
	var opened := await _open_spind(Vector2(1280, 720))
	var wardrobe: Control = opened[1]
	for slot: String in wardrobe._tabs:
		wardrobe._tabs[slot].button_pressed = true
		wardrobe._show_slot(slot)
		await _frames(1)
		var layout: Array = wardrobe._layout
		for section: Array in [layout[1], layout[2]]:
			var items: Array = []
			for id: String in section:
				if id == "":
					continue # „Nichts“ steht immer vorn
				items.append(EmoteRegistry.get_emote(id) if slot == "emote" else CosmeticRegistry.get_cosmetic(id))
			for i in range(1, items.size()):
				_check(not Unlockable.rarer_first(items[i], items[i - 1]),
						"Reiter %s: „%s“ (%s) steht nach „%s“ (%s)" % [slot, items[i].title, items[i].rarity_name(),
							items[i - 1].title, items[i - 1].rarity_name()])
		_check(layout[1].size() == 0 or slot == "emote" or layout[1][0] == "", "Reiter %s: „Nichts“ nicht vorn" % slot)
	opened[0].queue_free()
	await _frames(1)


func _lineup_of(background: PartyBackground, id: int) -> Character:
	for c: Character in background._lineup:
		if c.visible and c.get_meta(&"peer", 0) == id:
			return c
	return null


func _test_lineup() -> void:
	NetworkManager.players.clear()
	NetworkManager.players[ME] = _player("Anna", 0, 0)
	NetworkManager.players[2] = _player("Ben", 1, 1)
	NetworkManager.players[3] = _player("Cem", 2, 2)
	var background := PartyBackground.new()
	add_child(background)
	var show := func() -> void: background.show_lineup(NetworkManager.get_sorted_ids())
	NetworkManager.players_changed.connect(show)
	NetworkManager.players_changed.emit()
	await _frames(1)
	# Farbe im Spind gewählt (Server)
	_check(NetworkManager.server_set_color(2, 5), "Farbe 5 frei")
	_check(_lineup_of(background, 2)._color == PlayerColors.get_color(5), "Ben ist nach neuer Farbe nicht umgefärbt")
	# Stand vom Server bei einem Client
	var state := NetworkManager.players.duplicate(true)
	state[3]["color"] = 7
	state[3]["name"] = "Cem2"
	NetworkManager._rpc_sync_players(state)
	var cem := _lineup_of(background, 3)
	_check(cem._color == PlayerColors.get_color(7), "Cem ist nach dem Stand vom Server nicht umgefärbt")
	_check(cem.get_node("Model/NameTag").text.contains("Cem2"), "Cems Name nicht erneuert")
	# Ben geht, Cem rückt nach, Dora kommt später dazu: jeder steht mit eigener Farbe und gehört zu sich
	NetworkManager.players.erase(2)
	NetworkManager.players_changed.emit()
	NetworkManager.players[4] = _player("Dora", 9, 3)
	NetworkManager.players_changed.emit()
	for id: int in [ME, 3, 4]:
		var c := _lineup_of(background, id)
		_check(c != null and c._peer_id == id, "Figur von %d gehört nicht zum Spieler" % id)
		_check(c != null and c._color == NetworkManager.get_player_color(id), "Figur von %d hat die falsche Farbe" % id)
	_check(_lineup_of(background, 2) == null, "Ben steht nach dem Gehen noch da")
	# Frei gewordene Plätze vergessen ihren Spieler
	NetworkManager.players.erase(4)
	NetworkManager.players.erase(3)
	NetworkManager.players_changed.emit()
	for c: Character in background._lineup:
		_check(c.visible == (c.get_meta(&"peer", 0) == ME), "Leerer Platz merkt sich noch einen Spieler")
	NetworkManager.players_changed.disconnect(show)
	background.queue_free()
	await _frames(1)


## Zwei Wünsche innerhalb der Bremse: Der zweite darf nicht verloren gehen. Auch nach einem Ruckler: Die Bremse
## misst die Wanduhr, create_timer dagegen zählt die Bilddauern, und die des letzten Bildes gehört schon dazu. Nach einem
## langen Bild ist ein Timer deshalb sofort abgelaufen (der Test wurde so unter Last rot, obwohl der Wunsch noch kam).
func _test_late_cosmetics() -> void:
	for hitch: int in [0, 300]:
		await _frames(1)
		OS.delay_msec(hitch)
		await _frames(1)
		var where := "Bild davor %d ms länger" % hitch
		_first_wish()
		NetworkManager._server_set_cosmetics(ME, { "face": "sonnenbrille" })
		NetworkManager._server_set_cosmetics(ME, { "beard": "schnurrbart" })
		_check(NetworkManager.get_player_cosmetics(ME) == { "hair": "partyhut" }, "Bremse wirkt nicht (%s)" % where)
		await _after_brake()
		_check(NetworkManager.get_player_cosmetics(ME) == { "beard": "schnurrbart" },
				"Letzter Wunsch kurz nach dem ersten ging verloren (%s): %s" % [where, NetworkManager.get_player_cosmetics(ME)])
	# Der dritte Wunsch kommt nach der Pause, aber noch vor dem Nachholen des zweiten: Der ältere darf ihn nicht ersetzen
	_first_wish()
	NetworkManager._server_set_cosmetics(ME, { "face": "sonnenbrille" })
	NetworkManager._cosmetic_times[ME] -= NetworkManager.COSMETIC_PAUSE
	NetworkManager._server_set_cosmetics(ME, { "beard": "schnurrbart" })
	_check(NetworkManager.get_player_cosmetics(ME) == { "beard": "schnurrbart" }, "Dritter Wunsch nach der Pause nicht angezogen")
	await _after_brake()
	_check(NetworkManager.get_player_cosmetics(ME) == { "beard": "schnurrbart" },
			"Älterer Wunsch hat den letzten ersetzt: %s" % NetworkManager.get_player_cosmetics(ME))


## Neuer Spieler zieht den Partyhut an; die Bremse zählt ab jetzt.
func _first_wish() -> void:
	NetworkManager.players.clear()
	NetworkManager.players[ME] = _player("Anna", 0, 0)
	PlayerProfiles._account_info.erase(ME)
	NetworkManager._cosmetic_times.clear()
	NetworkManager._cosmetic_pending.clear()
	NetworkManager._server_set_cosmetics(ME, { "hair": "partyhut" })
	_check(NetworkManager.get_player_cosmetics(ME) == { "hair": "partyhut" }, "Erster Wunsch nicht angezogen")
	NetworkManager._cosmetic_times[ME] = Time.get_ticks_msec() # das Anziehen selbst kann unter Last dauern


## Wartet, bis alles Nachgeholte angekommen sein muss: zwei Pausen auf der Wanduhr (dieselbe Uhr wie die Bremse), und
## danach noch ein paar Bilder, weil Timer nur einmal je Bild ablaufen.
func _after_brake() -> void:
	var until := Time.get_ticks_msec() + 2 * NetworkManager.COSMETIC_PAUSE + 50
	while Time.get_ticks_msec() < until:
		await _frames(1)
	await _frames(5)
