extends Node
## Test von Spind und Lobby-Aufstellung ohne Fenster (als Szene, weil das Spiel die Autoloads braucht):
##   godot --headless --path . res://tools/spind_lobby_test.tscn
## - Spind (in der Reiterleiste): Alle Reiter, Farbknöpfe und die Liste liegen ganz im Bild, bei
##   1280×720, 16:10, Ultrawide und breiter, mit wenig und mit allem freigeschaltet; die Figur
##   überdeckt nichts.
## - Spind: Listen nach Seltenheit (seltenste oben, in einer Stufe nach Name), auch bei den Emotes.
## - Aufstellung der Lobby: Farbe und Name folgen jeder Änderung, auch über den Stand vom Server
##   und für später Beitretende; frei gewordene Plätze richten den nächsten Spieler neu ein.
## - Server: Zwei Kosmetik-Wünsche kurz hintereinander, der zweite gilt (wird nachgeholt).
## Endet mit 0 (alles gut) oder 1.

const HubBar := preload("res://ui/hub_bar.gd")
const Cosmetic := preload("res://core/cosmetics/cosmetic.gd")
const CosmeticRegistry := preload("res://core/cosmetics/cosmetic_registry.gd")
const CosmeticStats := preload("res://core/cosmetics/cosmetic_stats.gd")
const EmoteRegistry := preload("res://core/emotes/emote_registry.gd")
const Unlockable := preload("res://core/unlockable.gd")
const PlayerColors := preload("res://core/player_colors.gd")
const ME := 1
## Bildgrößen der Oberfläche (canvas_items, 1280×720 mit „expand“): 16:9, 16:10, 21:9, 32:9
const SIZES: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1280, 800), Vector2i(1680, 720), Vector2i(2560, 720)]

var _failed := 0
var _checks := 0


func _ready() -> void:
	NetworkManager.mode = NetworkManager.Mode.HOST
	NetworkManager.set("_joined", true)
	NetworkManager.players[ME] = _player("Alexandra Mey 01", 0, 0)
	CosmeticProgress._persistent = false
	CosmeticProgress._data = CosmeticStats.normalize(null)
	await _test_layout("Startstand")
	for cosmetic in CosmeticRegistry.all():
		CosmeticProgress._data["unlocked"].append(cosmetic.id)
	for emote in EmoteRegistry.all():
		CosmeticProgress._data["unlocked"].append(emote.id)
	await _test_layout("alles frei")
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
func _open_spind(area: Vector2i) -> Array:
	var root := Control.new()
	add_child(root)
	root.size = area
	var bar := HubBar.new("Lobby", "Verlassen")
	root.add_child(bar)
	await _frames(1)
	bar.select("spind")
	await _frames(4)
	return [root, bar.page()]


func _test_layout(stage: String) -> void:
	for area in SIZES:
		var opened := await _open_spind(area)
		var wardrobe: Control = opened[1]
		var screen := Rect2(Vector2.ZERO, Vector2(area))
		var where := "%s, %d×%d" % [stage, area.x, area.y]
		for slot: String in wardrobe._tabs:
			var tab: Button = wardrobe._tabs[slot]
			_check(screen.encloses(tab.get_global_rect()), "Reiter „%s“ ragt aus dem Bild (%s): %s" % [tab.text, where, tab.get_global_rect()])
			_check(tab.get_global_rect().size.x + 0.5 >= tab.get_combined_minimum_size().x, "Reiter „%s“ zu schmal (%s)" % [tab.text, where])
		for button: Button in wardrobe._color_buttons:
			_check(screen.encloses(button.get_global_rect()), "Farbknopf ragt aus dem Bild (%s)" % where)
		var scroll: Control = wardrobe._scroll
		_check(screen.encloses(scroll.get_global_rect()), "Liste ragt aus dem Bild (%s)" % where)
		var preview: Rect2 = wardrobe._preview_view.get_global_rect()
		_check(preview.end.x <= scroll.get_global_rect().position.x and preview.end.x <= wardrobe._tabs["hair"].get_global_rect().position.x,
				"Figur überdeckt Reiter oder Liste (%s)" % where)
		_check(preview.size.x >= wardrobe.PREVIEW_MIN_WIDTH, "Figur zu schmal (%s): %d" % [where, preview.size.x])
		if area.x >= 1600:
			_check(preview.size.x >= wardrobe.PREVIEW_WIDTH, "Figur auf breitem Bild verkleinert (%s)" % where)
		opened[0].queue_free()
		await _frames(1)


## Jede Liste (Kosmetik je Platz, Emotes): Abschnitte nach Seltenheit absteigend, in einer Stufe nach Name.
func _test_order() -> void:
	var opened := await _open_spind(Vector2i(1280, 720))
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


## Zwei Wünsche innerhalb der Bremse: Der zweite darf nicht verloren gehen.
func _test_late_cosmetics() -> void:
	NetworkManager.players.clear()
	NetworkManager.players[ME] = _player("Anna", 0, 0)
	PlayerProfiles._account_info.erase(ME)
	NetworkManager.get("_cosmetic_times").clear()
	NetworkManager._server_set_cosmetics(ME, { "hair": "partyhut" })
	_check(NetworkManager.get_player_cosmetics(ME) == { "hair": "partyhut" }, "Erster Wunsch nicht angezogen")
	NetworkManager._server_set_cosmetics(ME, { "face": "sonnenbrille" })
	NetworkManager._server_set_cosmetics(ME, { "beard": "schnurrbart" })
	_check(NetworkManager.get_player_cosmetics(ME) == { "hair": "partyhut" }, "Bremse wirkt nicht")
	await get_tree().create_timer(NetworkManager.COSMETIC_PAUSE / 1000.0 + 0.1).timeout
	_check(NetworkManager.get_player_cosmetics(ME) == { "beard": "schnurrbart" },
			"Letzter Wunsch kurz nach dem ersten ging verloren: %s" % NetworkManager.get_player_cosmetics(ME))
