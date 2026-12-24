extends Node
## Passen alle Namen, Beschreibungen und Ladetipps in jeder übersetzten Sprache an ihren Platz? Geprüft werden die
## Modusauswahl, die Karten der Abstimmung, der Ladescreen, die Ansage der Mutation, Spind, Shop, Battle Pass und Emote-Rad:
##   godot --headless --path . res://tools/sprachen_layout_test.tscn
##   … -- --bilder ORDNER [--nur en]   speichert dazu Bilder (braucht ein Fenster)
## Endet mit 0 (alles gut) oder 1. Deutsch läuft mit, zählt aber nur als Vergleich (gekürzte Texte dort sind bekannt).

const MinigameRegistry := preload("res://core/minigame_registry.gd")
const CosmeticRegistry := preload("res://core/cosmetics/cosmetic_registry.gd")
const EmoteRegistry := preload("res://core/emotes/emote_registry.gd")
const ModeMenu := preload("res://ui/mode_menu.gd")
const VoteCard := preload("res://ui/vote_card.gd")
const MutationSplash := preload("res://ui/mutation_splash.gd")
const RoundOverlayScene := preload("res://ui/round_overlay.tscn")
const Wardrobe := preload("res://ui/wardrobe.gd")
const ShopPanel := preload("res://ui/shop_panel.gd")
const BattlePassPanel := preload("res://ui/battle_pass_panel.gd")
const EmoteWheel := preload("res://ui/emote_wheel.gd")
const CmdLine := preload("res://core/cmdline.gd")
const SCREEN := Rect2(-1, -1, 1282, 722)

var _failed := 0
var _checks := 0
var _cut := {} # Sprache -> gekürzte Texte
var _pictures := ""
var _stage: Control


func _ready() -> void:
	PartyTheme.install()
	get_tree().node_added.connect(PartyTheme.on_node_added)
	NetworkManager.mode = NetworkManager.Mode.HOST
	NetworkManager.set("_joined", true)
	GameManager.set_process(false)
	for id in range(1, 5):
		NetworkManager.players[id] = { "name": "Spieler %d" % id, "color": id - 1, "ready": true, "order": id, "cosmetics": {} }
	_pictures = CmdLine.get_value("bilder")
	if _pictures != "":
		DirAccess.make_dir_recursive_absolute(_pictures)
	for id: String in Languages.choices(["en"]):
		if CmdLine.has_flag("nur") and CmdLine.get_value("nur") != id:
			continue
		Languages.apply(id)
		_cut[id] = []
		_stage = Control.new()
		_stage.size = Vector2(1280, 720)
		add_child(_stage)
		await _test_mode_menu()
		await _test_vote_cards()
		await _test_loading_screens()
		await _test_mutations()
		await _test_wardrobe()
		await _test_shop()
		await _test_battle_pass()
		_test_emote_wheel()
		_stage.free()
		print("%s: %d gekürzte Texte" % [id, _cut[id].size()])
		if id == Languages.ORIGINAL:
			print("  " + "\n  ".join(_cut[id]))
		else:
			_check(_cut[id].is_empty(), "%s, abgeschnitten:\n  %s" % [id, "\n  ".join(_cut[id])])
	Languages.apply("de")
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


func _shoot(what: String) -> void:
	if _pictures == "":
		return
	await _frames(3)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [_pictures, Languages.active(), what])


## Alle sichtbaren Texte unter root, die nicht ganz zu lesen sind.
func _collect(root: Node, what: String) -> void:
	for node: Control in root.find_children("*", "Control", true, false):
		if not node.is_visible_in_tree():
			continue
		var cut := false
		if node is Label and node.text != "":
			if node.autowrap_mode != TextServer.AUTOWRAP_OFF:
				cut = node.get_line_count() > node.get_visible_line_count()
			elif node.clip_text or node.text_overrun_behavior != TextServer.OVERRUN_NO_TRIMMING:
				cut = _width(node, node.atr(node.text)) > node.size.x + 1.0
		elif node is Button and node.text != "" and (node.clip_text or node.text_overrun_behavior != TextServer.OVERRUN_NO_TRIMMING):
			for line: String in node.atr(node.text).split("\n"):
				cut = cut or _width(node, line) > node.size.x + 1.0
		_checks += 1
		if cut:
			_cut[Languages.active()].append("%s: %s" % [what, node.atr(node.text)])


func _width(node: Control, text: String) -> float:
	return node.get_theme_font("font").get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, node.get_theme_font_size("font_size")).x


# --- Modi -----------------------------------------------------------------------------

func _test_mode_menu() -> void:
	var menu := ModeMenu.new()
	_stage.add_child(menu)
	await _frames(3)
	_collect(menu, "Modusauswahl")
	_check(SCREEN.size >= menu.get_combined_minimum_size(), "Modusauswahl zu groß")
	var titles: Array = menu._cards.map(func(c: Dictionary) -> String: return tr(c["info"].title).to_lower())
	_check(titles.size() == MinigameRegistry.all_infos().size(), "Modi fehlen im Menü")
	var scroll: ScrollContainer = menu.find_children("*", "ScrollContainer", true, false)[0]
	if _pictures != "":
		var page := 0
		while page * 500 < scroll.get_v_scroll_bar().max_value:
			scroll.scroll_vertical = page * 500
			await _shoot("modi_%02d" % page)
			page += 1
	menu.free()


func _test_vote_cards() -> void:
	var infos := MinigameRegistry.all_infos()
	for i in range(0, infos.size(), 3):
		var cards: Array[Node] = []
		for k in range(i, mini(i + 3, infos.size())):
			var card := VoteCard.new()
			card.setup(infos[k], Color(1.0, 0.8, 0.3))
			_stage.add_child(card)
			card.position = Vector2(60 + (k - i) * 400, 150)
			card.set_process(false)
			cards.append(card)
		await _frames(2)
		for card in cards:
			_collect(card, "Abstimmung")
		await _shoot("abstimmung_%02d" % (i / 3))
		for card in cards:
			card.free()


## Ladescreen jedes Minispiels, ohne und mit jeder Mutation: nichts darf aus dem Bild ragen.
func _test_loading_screens() -> void:
	var ids: Array[int] = [1, 2, 3, 4]
	GameManager.participants = ids
	GameManager.round_index = 1
	for info in MinigameRegistry.all_infos():
		for index in range(-1, info.mutations.size()):
			GameManager.minigame_id = info.id
			GameManager.mutation_id = info.mutations[index].id if index >= 0 else ""
			GameManager.record = { "variant": Loc.msg_n("%d Spieler", "%d Spieler", 4), "value": 120.0, "name": "Alexandra Mey 01", "date": "2026-12-11" } \
					if info.record != MinigameInfo.Record.NONE else {}
			GameManager.phase = GameManager.Phase.INTRO
			var overlay := RoundOverlayScene.instantiate()
			_stage.add_child(overlay)
			await _frames(3)
			var what := "Ladescreen %s/%s" % [info.id, GameManager.mutation_id]
			for node: Control in overlay.find_children("*", "Control", true, false):
				if node.is_visible_in_tree() and (node is Label or node is RichTextLabel or node is PanelContainer):
					_check(SCREEN.encloses(Rect2(node.global_position, node.size)), "%s (%s) ragt hinaus: %s %s" % [
							what, Languages.active(), node.name, Rect2(node.global_position, node.size)])
			if index < 0 or info.id in ["kartrennen", "spelling_bee"]:
				await _shoot("laden_%s_%s" % [info.id, GameManager.mutation_id])
			overlay.free()
	GameManager.record = {}


func _test_mutations() -> void:
	for info in MinigameRegistry.all_infos():
		for mutation in info.mutations:
			GameManager.minigame_id = info.id
			GameManager.mutation_id = mutation.id
			var splash := MutationSplash.new()
			_stage.add_child(splash)
			await _frames(2)
			for label: Label in splash.find_children("*", "Label", true, false):
				_check(SCREEN.encloses(Rect2(label.position + label.get_parent().global_position, label.size)),
						"Ansage %s/%s (%s) ragt hinaus" % [info.id, mutation.id, Languages.active()])
			splash.free()
	GameManager.phase = GameManager.Phase.LOBBY
	GameManager.minigame_id = ""
	GameManager.mutation_id = ""


# --- Kosmetik und Emotes ------------------------------------------------------------------

func _test_wardrobe() -> void:
	var page := Wardrobe.new()
	page.set("embedded", true)
	_stage.add_child(page)
	await _frames(3)
	for slot: String in page._tabs:
		page._tabs[slot].button_pressed = true
		page._tabs[slot].pressed.emit()
		await _frames(3)
		_collect(page, "Spind")
		await _shoot("spind_" + slot)
	# Beschreibung unter der Liste, bei jedem Stück
	var hint: Label = page._hint_label
	for item: Variant in CosmeticRegistry.all() + EmoteRegistry.all():
		hint.text = tr("Anprobe, noch gesperrt: %s. %s") % [item.unlock_text(), tr(item.description)]
		await get_tree().process_frame
		if hint.get_line_count() > hint.get_visible_line_count():
			_cut[Languages.active()].append("Spind, Beschreibung: " + hint.text)
	page.free()


## Jedes Stück, das es im Shop geben kann, einmal als kleine und als große Karte.
func _test_shop() -> void:
	var items: Array = (CosmeticRegistry.all() + EmoteRegistry.all()).filter(func(i: Variant) -> bool: return i.source == "shop")
	for start in range(0, items.size(), 6):
		var offer: Array = []
		for k in range(start, mini(start + 6, items.size())):
			offer.append({ "id": items[k].id, "price": items[k].price, "owned": k % 3 == 0, "featured": k - start < 2 })
		var shop := ShopPanel.new()
		shop.set("embedded", true)
		_stage.add_child(shop)
		shop._show_offer({ "coins": 300, "items": offer, "next_rotation_at": 0 })
		await _frames(3)
		_collect(shop, "Shop")
		await _shoot("shop_%02d" % (start / 6))
		shop.free()


func _test_battle_pass() -> void:
	var page := BattlePassPanel.new()
	page.set("embedded", true)
	_stage.add_child(page)
	await _frames(3)
	_collect(page, "Battle Pass")
	page.free()


func _test_emote_wheel() -> void:
	for emote: Variant in EmoteRegistry.all():
		if ThemeDB.fallback_font.get_string_size(tr(emote.title), HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x > EmoteWheel.BUTTON_SIZE - 8.0:
			_cut[Languages.active()].append("Emote-Rad: " + tr(emote.title))
