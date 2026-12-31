extends Node
## Test des Kosmetik-Fensters ohne Fenster (als Szene, weil das Spiel die Autoloads braucht):
##   godot --headless --path . res://tools/kosmetik_menue_test.tscn
## Wählt in jeder Kategorie mit Maus, Tastatur und Gamepad Stücke aus: Die Liste darf dabei nicht
## springen und der Fokus nicht verloren gehen. Endet mit 0 (alles gut) oder 1.
## Testlauf-Zeit: 600   (rund 180 s reine Rechenzeit, auf vollem Rechner 230 bis über 300 s Wanduhr)

const HaengerMelder := preload("res://tools/haenger_melder.gd")
const Wardrobe := preload("res://ui/wardrobe.gd")
const Cosmetic := preload("res://core/cosmetics/cosmetic.gd")
const CosmeticRegistry := preload("res://core/cosmetics/cosmetic_registry.gd")
const CosmeticStats := preload("res://core/cosmetics/cosmetic_stats.gd")
## Eigene ID ohne Verbindung (Host, Gast). Der „Server“ lässt nur Freigeschaltetes durch (PlayerProfiles).
const ME := 1

var _menu: Wardrobe
var _watch_stall: HaengerMelder # Task 3632: blieb einmal ohne Ausgabe bis zum Zeitlimit stehen
var _scroll: ScrollContainer
var _failed := 0
var _checks := 0


func _ready() -> void:
	_watch_stall = HaengerMelder.start(self)
	# Host ohne Netzwerk: Die Auswahl landet direkt beim „Server“
	NetworkManager.mode = NetworkManager.Mode.HOST
	NetworkManager.set("_joined", true)
	NetworkManager.players[ME] = { "name": "S1", "color": 0, "ready": false, "order": 0, "cosmetics": {} }
	# Den echten Spielstand nicht anfassen und nicht von ihm abhängen: leerer Fortschritt
	CosmeticProgress._persistent = false
	CosmeticProgress._data = CosmeticStats.normalize(null)
	# Der „Server“ prüft das Freigeschaltete: _mirror() gibt ihm denselben Stand wie dem Test
	get_window().size = Vector2i(1280, 720)
	_unlock_all()
	_menu = Wardrobe.new()
	add_child(_menu)
	_scroll = _menu._scroll
	await _frames(4)
	_check(_menu.get_viewport().gui_get_focus_owner() != null, "am Anfang kein Fokus")
	_check(Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size).encloses(
			_menu.find_child("*PanelContainer*", false, false).get_global_rect()), "Fenster passt nicht in 1280x720")
	for slot: String in Cosmetic.SLOTS:
		_step("Kategorie " + slot)
		await _test_slot(slot)
	_step("Tasten")
	await _test_keys()
	_step("Gesperrte")
	await _test_locked()
	_step("Freischalten")
	await _test_unlock()
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


## Steht sofort im Log: Bei einem Hänger sieht man, wie weit der Test kam.
func _step(what: String) -> void:
	_watch_stall.step = what
	print("%.1f s: %s" % [Time.get_ticks_msec() / 1000.0, what])


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _unlock_all() -> void:
	CosmeticProgress._data["equipped"].clear()
	for cosmetic in CosmeticRegistry.all():
		if not CosmeticProgress._data["unlocked"].has(cosmetic.id):
			CosmeticProgress._data["unlocked"].append(cosmetic.id)
	_mirror()


## Alles wieder sperren bis auf die freien Stücke.
func _lock_all() -> void:
	CosmeticProgress._data["equipped"].clear()
	CosmeticProgress._data["unlocked"].assign(CosmeticRegistry.all().filter(
			func(c: Cosmetic) -> bool: return c.unlock_type == "start").map(func(c: Cosmetic) -> String: return c.id))
	_mirror()


## Gibt dem „Server“ dieselben Freischaltungen wie dem Fortschritt des Tests.
func _mirror() -> void:
	PlayerProfiles.set_account_info(ME, {"unlocked": CosmeticProgress._data["unlocked"].duplicate(),
			"equipped": CosmeticProgress._data["equipped"].duplicate()})


func _of_slot(slot: String) -> Array:
	return CosmeticRegistry.all().filter(func(c: Cosmetic) -> bool: return c.slot == slot)


func _card(id: String) -> Button:
	for card: Button in _menu._list.find_children("*", "Button", true, false):
		if str(card.get_meta(&"cosmetic_id")) == id:
			return card
	return null


func _bottom() -> int:
	return int(_scroll.get_v_scroll_bar().max_value - _scroll.get_v_scroll_bar().page)


func _focus_id() -> String:
	var focused := get_viewport().gui_get_focus_owner()
	return str(focused.get_meta(&"cosmetic_id")) if focused and focused.has_meta(&"cosmetic_id") else "-"


func _send(event: InputEvent) -> void:
	get_viewport().push_input(event)


func _mouse(at: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	event.position = at
	event.global_position = at
	event.pressed = pressed
	_send(event)


func _hover(at: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = at
	event.global_position = at
	_send(event)


## Mitte des sichtbaren Teils einer Karte
func _point(card: Control) -> Vector2:
	return card.get_global_rect().intersection(_scroll.get_global_rect()).get_center()


func _click(at: Vector2) -> void:
	_hover(at)
	_mouse(at, true)
	await _frames(1)
	_mouse(at, false)


func _confirm(gamepad: bool) -> void:
	for down: bool in [true, false]:
		if gamepad:
			var button := InputEventJoypadButton.new()
			button.button_index = JOY_BUTTON_A
			button.pressed = down
			_send(button)
		else:
			var key := InputEventKey.new()
			key.keycode = KEY_ENTER
			key.physical_keycode = KEY_ENTER
			key.pressed = down
			_send(key)
		await _frames(1)


## Beobachtet einige Frames lang, ob etwas springt. Am Anfang eines Frames steht alles so,
## wie es im vorigen gezeichnet wurde.
func _watch(what: String, scroll: int, focus: String, rect: Rect2, count := 6) -> void:
	for i in count:
		await get_tree().process_frame
		if _scroll.scroll_vertical != scroll:
			_check(false, "%s: Liste springt von %d auf %d (Bild %d)" % [what, scroll, _scroll.scroll_vertical, i])
			return
		if _focus_id() != focus:
			_check(false, "%s: Fokus springt von „%s“ auf „%s“" % [what, focus, _focus_id()])
			return
		if _scroll.get_global_rect() != rect:
			_check(false, "%s: Liste verschiebt sich von %s nach %s" % [what, rect, _scroll.get_global_rect()])
			return
	_check(true, what)


func _test_slot(slot: String) -> void:
	var tab: Button = _menu._tabs[slot]
	await _click(tab.get_global_rect().get_center())
	await _frames(3)
	_check(_menu._slot == slot and _scroll.scroll_vertical == 0, slot + ": Kategorie beginnt nicht oben")
	var pieces := _of_slot(slot)
	# Plätze mit wenigen Stücken (z. B. Kleidung) passen ganz ins Fenster, die übrigen müssen rollen
	_check(_bottom() > 40 or pieces.size() < 6, slot + ": Liste ist zu kurz zum Rollen")
	for place: float in [0.4, 1.0]:
		# Mit der Maus: ein Stück, das bei dieser Lage ganz oder halb zu sehen ist
		for cosmetic: Cosmetic in pieces:
			_scroll.scroll_vertical = int(_bottom() * place)
			await _frames(2)
			var card := _card(cosmetic.id)
			if card.get_global_rect().intersection(_scroll.get_global_rect()).size.y < 60.0:
				continue
			var scroll := _scroll.scroll_vertical
			var rect := _scroll.get_global_rect()
			var what := "%s bei %d, %s" % [slot, scroll, cosmetic.id]
			await _click(_point(card))
			await _watch(what + " mit der Maus an", scroll, cosmetic.id, rect)
			_check(CosmeticProgress.get_equipped().get(slot) == cosmetic.id, what + ": nicht angezogen")
			_check(is_instance_valid(get_viewport().gui_get_hovered_control()) \
					and get_viewport().gui_get_hovered_control() == _card(cosmetic.id), what + ": Maus zeigt nicht mehr auf die Karte")
			_check(_worn() == [cosmetic.id], what + ": Karten zeigen %s als angezogen" % [_worn()])
			for gamepad: bool in [false, true]:
				await _confirm(gamepad)
				await _watch(what + (" mit dem Gamepad" if gamepad else " mit der Tastatur"), scroll, cosmetic.id, rect)
			# Kommt der Stand zwischen Drücken und Loslassen, zählt der Klick trotzdem
			CosmeticProgress.equip(slot, "")
			await _watch(what + " aus", scroll, cosmetic.id, rect)
			_check(_worn() == [""], what + ": nach dem Ausziehen zeigen die Karten %s" % [_worn()])
			_mouse(_point(_card(cosmetic.id)), true)
			await _frames(1)
			_server_confirms()
			await _frames(2)
			_mouse(_point(_card(cosmetic.id)), false)
			await _watch(what + " während der Antwort", scroll, cosmetic.id, rect)
			_check(CosmeticProgress.get_equipped().get(slot) == cosmetic.id, what + ": Klick ging verloren")
			_server_confirms()
			await _watch(what + " nach der Antwort", scroll, cosmetic.id, rect)
	# Etwas später geht die Auswahl wirklich an den „Server“, der sie an alle schickt
	_scroll.scroll_vertical = _bottom()
	await _frames(2)
	var last_card := _card(pieces[-1].id)
	last_card.grab_focus()
	await _frames(2)
	var before := [_scroll.scroll_vertical, _focus_id(), _scroll.get_global_rect()]
	await get_tree().create_timer(CosmeticProgress.SEND_DELAY + 0.1).timeout
	await _watch(slot + " nach dem Senden", before[0], before[1], before[2])
	_check(NetworkManager.get_player_cosmetics(ME).get(slot) == CosmeticProgress.get_equipped().get(slot),
			slot + ": Auswahl kam nicht beim Server an")
	# Wer mit der Maus rollt, während der Fokus weiter oben steht, bleibt beim Neuzeichnen dort
	_card("").grab_focus()
	await _frames(2)
	_scroll.scroll_vertical = _bottom()
	await _frames(2)
	var rolled := _scroll.scroll_vertical
	_server_confirms()
	await _watch(slot + " Fokus außer Sicht", rolled, "", _scroll.get_global_rect())


## Der Server schickt den Stand der Spieler (noch einmal), die Auswahl meldet sich.
func _server_confirms() -> void:
	NetworkManager.players_changed.emit()
	GameManager.state_changed.emit()
	CosmeticProgress.changed.emit()


## Kennungen der Karten, auf denen „Angezogen“ steht
func _worn() -> Array:
	var ids := []
	for card: Button in _menu._list.find_children("*", "Button", true, false):
		if card.find_children("*", "Label", true, false).any(func(l: Label) -> bool: return l.text == "Angezogen"):
			ids.append(str(card.get_meta(&"cosmetic_id")))
	return ids


## Beim Blättern mit Tastatur und Gamepad rollt die Liste mit, so dass man die Karte sieht.
func _test_keys() -> void:
	_menu._show_slot(Cosmetic.SLOTS[0])
	await _frames(3)
	_card("").grab_focus()
	for i in 20:
		var down := InputEventAction.new()
		down.action = "ui_down" if i < 10 else "ui_up"
		down.pressed = true
		_send(down)
		await _frames(2)
		var focused := get_viewport().gui_get_focus_owner()
		if _focus_id() != "-":
			_check(_scroll.get_global_rect().grow(1).encloses(focused.get_global_rect()),
					"Blättern: Karte „%s“ ist nicht ganz zu sehen" % _focus_id())
			if i == 4:
				_check(_scroll.scroll_vertical > 0, "Blättern: Liste rollt nicht mit")


## Gesperrte Stücke anprobieren: auch dabei bleibt alles stehen, ebenso die Liste selbst, wenn
## der Erklärtext darunter länger wird.
func _test_locked() -> void:
	_lock_all()
	CosmeticProgress.changed.emit()
	for slot: String in Cosmetic.SLOTS:
		_menu._tabs[slot].button_pressed = true
		_menu._show_slot(slot)
		await _frames(3)
		for cosmetic: Cosmetic in _of_slot(slot):
			var card := _card(cosmetic.id)
			card.grab_focus()
			await _frames(2)
			var scroll := _scroll.scroll_vertical
			var rect := _scroll.get_global_rect()
			await _click(_point(card))
			await _watch("%s anprobiert" % cosmetic.id, scroll, cosmetic.id, rect)
			_server_confirms()
			await _watch("%s anprobiert, Antwort" % cosmetic.id, scroll, cosmetic.id, rect)
			_check(_menu._try_label.visible == (cosmetic.unlock_type != "start"), cosmetic.id + ": Anprobe falsch angezeigt")


## Wird ein Stück frei, während das Fenster offen ist, wandert seine Karte nach oben; die Liste
## bleibt, wo sie ist, und der Fokus auf seiner Karte.
func _test_unlock() -> void:
	var slot: String = Cosmetic.SLOTS[0]
	_lock_all()
	_menu._show_slot(slot)
	await _frames(3)
	var locked := _of_slot(slot).filter(func(c: Cosmetic) -> bool: return c.unlock_type != "start")
	var target: Cosmetic = locked[-1]
	_card(target.id).grab_focus()
	await _frames(2)
	_scroll.scroll_vertical = int(_bottom() * 0.8)
	await _frames(2)
	var scroll := _scroll.scroll_vertical
	CosmeticProgress._data["unlocked"].append(locked[0].id)
	_mirror()
	_server_confirms()
	await _watch("anderes Stück wird frei", scroll, target.id, _scroll.get_global_rect())
	CosmeticProgress._data["unlocked"].append(target.id)
	_mirror()
	_server_confirms()
	await _watch("Stück mit Fokus wird frei", scroll, target.id, _scroll.get_global_rect())
	_check(_card(target.id).find_children("*", "Label", true, false).any(
			func(l: Label) -> bool: return l.text == "Freigeschaltet"), "freies Stück sieht noch gesperrt aus")
	var cards := _menu._list.find_children("*", "Button", true, false)
	_check(cards.size() == _of_slot(slot).size() + 1, "Karten fehlen oder sind doppelt")
