extends Node
## Test der Lade-Clips im Ladescreen (ui/loading_clip.gd, assets/ladeclips/) ohne Fenster:
##   godot --headless --path . res://tools/ladeclips_test.tscn
## Prüft: jeder Modus und jede Mutation hat einen Kurztext (kurz, mit markiertem Kernpunkt, gültigen
## Tasten), es gibt keine verwaisten Texte oder Clips, jeder Clip lässt sich abspielen und ist klein,
## eine Mutation zeigt ihren eigenen Clip bzw. einen markierten Satz, die Kurztexte stimmen mit der
## Startmeldung der Hilfen im Spiel überein, und der Ladescreen passt auf 1280×720.
## Endet mit 0 (alles gut) oder 1.

const LoadingClip := preload("res://ui/loading_clip.gd")
const RoundOverlayScene := preload("res://ui/round_overlay.tscn")
const MinigameRegistry := preload("res://core/minigame_registry.gd")
const Teams := preload("res://core/teams.gd")

## Größte erlaubte Länge eines Clips (Bytes) und eines Kurztexts (Zeichen ohne Auszeichnung).
const MAX_CLIP_BYTES := 600 * 1024
const MAX_TIP_CHARS := 140
## Mindestbreite eines Clips in Pixeln: Der Ladescreen zeigt ihn bei 1080p rund 600 Pixel breit, kleiner
## aufgenommen wirkt er verpixelt.
const MIN_CLIP_WIDTH := 960
## Clips, die noch in der alten Auflösung (480×270) vorliegen, weil ihr Modus gerade umgebaut wird. Nach dem
## Umbau neu aufnehmen (tools/lade_clips.sh ID) und hier streichen.
const LOW_RES_CLIPS := ["mongo_taktik", "woolblock"]
## Modi mit Startmeldung der Hilfen im Spiel (minigames/shared/game_help.gd): Deren Ziel steht wörtlich
## im Kurztext, damit Ladescreen und Startmeldung dasselbe sagen.
const HELP_GOALS := ["stichfest", "mongo_boerse", "mongo_kueche", "ritterturnier", "mongo_imbiss", "brueckenbauer"]

var _failed := 0
var _checks := 0


func _ready() -> void:
	get_window().size = Vector2i(1280, 720) # wie im Spiel (ohne Bildschirm sonst 1280×1280)
	_test_markup()
	_test_texts()
	_test_files()
	_test_help_goals()
	await _test_blocks()
	await _test_overlay()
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


## Text ohne Auszeichnung, wie man ihn liest.
func _plain(source: String) -> String:
	var label := RichTextLabel.new()
	label.bbcode_enabled = true
	label.text = LoadingClip.markup(source)
	var text := label.get_parsed_text()
	label.free()
	return text


func _test_markup() -> void:
	var code := LoadingClip.markup("*Ziel* mit {jump} und ~Gefahr~ [x]")
	_check(code.contains("[color=#%s]Ziel[/color]" % LoadingClip.GOAL_COLOR.to_html(false)), "Ziel nicht gold: " + code)
	_check(code.contains("[color=#%s]Gefahr[/color]" % LoadingClip.DANGER_COLOR.to_html(false)), "Gefahr nicht rot: " + code)
	_check(code.contains("[color=#%s]%s[/color]" % [LoadingClip.KEY_COLOR.to_html(false), Keybinds.label(&"jump")]),
			"Taste nicht eingesetzt/blau: " + code)
	_check(_plain("*Ziel* [x]") == "Ziel [x]", "Eckige Klammern werden als BBCode gelesen: " + _plain("*Ziel* [x]"))


func _test_texts() -> void:
	var tips := LoadingClip.load_tips()
	var modes: Dictionary = tips.get("modi", {})
	var mutations: Dictionary = tips.get("mutationen", {})
	var known_mutations: Array[String] = []
	for info: MinigameInfo in MinigameRegistry.all_infos():
		_check(modes.has(info.id), "Kein Kurztext für " + info.id)
		for mutation in info.mutations:
			known_mutations.append(info.id + "/" + mutation.id)
			_check(mutations.has(info.id + "/" + mutation.id), "Kein Kurztext für Mutation %s/%s" % [info.id, mutation.id])
	for id: String in modes:
		_check(MinigameRegistry.get_info(id) != null, "Kurztext für unbekannten Modus " + id)
	for key: String in mutations:
		_check(known_mutations.has(key), "Kurztext für unbekannte Mutation " + key)
	for key: String in modes.keys() + mutations.keys():
		var source: String = modes.get(key, mutations.get(key, ""))
		var plain := _plain(source)
		_check(source.count("*") % 2 == 0 and source.count("~") % 2 == 0, "%s: Markierung nicht geschlossen" % key)
		_check(source.count("*") >= 2, "%s: kein Kernpunkt markiert" % key)
		_check(not plain.contains("{") and not plain.contains("(nicht belegt)"), "%s: unbekannte Taste: %s" % [key, plain])
		_check(plain.length() <= MAX_TIP_CHARS, "%s: zu lang (%d Zeichen)" % [key, plain.length()])
		var sentences := 0
		for mark in [". ", "! ", "? "]:
			sentences += (plain + " ").count(mark)
		_check(sentences <= 2, "%s: mehr als zwei Sätze: %s" % [key, plain])


func _test_files() -> void:
	var names: Array[String] = []
	for info: MinigameInfo in MinigameRegistry.all_infos():
		names.append(info.id)
		for mutation in info.mutations:
			names.append(info.id + "-" + mutation.id)
	var clips := 0
	for file in DirAccess.get_files_at(LoadingClip.CLIP_DIR):
		if not file.ends_with(".ogv"):
			continue
		clips += 1
		var path := LoadingClip.CLIP_DIR + file
		_check(names.has(file.get_basename()), "Clip ohne Modus/Mutation: " + file)
		_check(FileAccess.get_file_as_bytes(path).size() <= MAX_CLIP_BYTES, "Clip zu groß: " + file)
		var stream := load(path) as VideoStream
		_check(stream != null, "Clip lädt nicht: " + file)
		var clip_size := theora_size(path)
		_check(clip_size.x >= MIN_CLIP_WIDTH or file.get_basename() in LOW_RES_CLIPS,
				"Clip zu klein aufgenommen (%d×%d): %s" % [clip_size.x, clip_size.y, file])
	_check(clips >= 20, "Nur %d Clips gefunden" % clips)


## Bildgröße eines Theora-Films aus seinem Kopf (PICW/PICH, je 24 Bit), (0, 0), wenn keiner da ist.
static func theora_size(path: String) -> Vector2i:
	var bytes := FileAccess.get_file_as_bytes(path)
	var head := PackedByteArray([0x80]) + "theora".to_ascii_buffer()
	var at := -1
	for i in mini(bytes.size(), 4096) - 23:
		if bytes.slice(i, i + 7) == head:
			at = i
			break
	if at < 0:
		return Vector2i.ZERO
	var w := (bytes[at + 14] << 16) | (bytes[at + 15] << 8) | bytes[at + 16]
	var h := (bytes[at + 17] << 16) | (bytes[at + 18] << 8) | bytes[at + 19]
	return Vector2i(w, h)


## Die Startmeldung der Hilfen (erstes Argument von _help.intro, für Mitspieler) steht wörtlich im
## Kurztext. Zuschauer haben eine eigene Startmeldung, deshalb reicht eine der Meldungen.
func _test_help_goals() -> void:
	var modes: Dictionary = LoadingClip.load_tips()["modi"]
	for id: String in HELP_GOALS:
		var source := FileAccess.get_file_as_string("res://minigames/%s/%s.gd" % [id, id])
		var tip := _plain(modes.get(id, ""))
		var goals: Array[String] = []
		var at := source.find("_help.intro(\"")
		while at >= 0:
			at += "_help.intro(\"".length()
			goals.append(source.substr(at, source.find("\"", at) - at))
			at = source.find("_help.intro(\"", at)
		_check(not goals.is_empty(), "%s: keine Startmeldung gefunden" % id)
		_check(goals.any(func(goal: String) -> bool: return tip.contains(goal)),
				"%s: Kurztext „%s“ ohne Startmeldung (%s)" % [id, tip, " / ".join(goals)])


func _test_blocks() -> void:
	for info: MinigameInfo in MinigameRegistry.all_infos():
		for mutation: MutationInfo in [null] + Array(info.mutations):
			var what := info.id + ("/" + mutation.id if mutation else "")
			var box: HBoxContainer = LoadingClip.create(info, mutation)
			add_child(box)
			var path := LoadingClip.clip_path(info, mutation)
			_check((box.player != null) == (path != ""), "%s: Clip %s nicht gezeigt" % [what, path])
			_check(box.player != null or box.picture != null, "%s: weder Clip noch Bild" % what)
			if mutation and ResourceLoader.exists("%s%s-%s.ogv" % [LoadingClip.CLIP_DIR, info.id, mutation.id]):
				_check(path.ends_with("-%s.ogv" % mutation.id), "%s: eigener Clip der Mutation fehlt" % what)
			var plain: String = box.text.get_parsed_text()
			if mutation:
				_check(plain.contains("Mutation „%s“:" % mutation.title), "%s: Satz zur Mutation fehlt" % what)
				var mode_tip := _plain(LoadingClip.tip_source(info.id, ""))
				_check(plain.contains(mode_tip) != mutation.replaces_description,
						"%s: Kurztext des Modus %s" % [what, "steht noch da" if mutation.replaces_description else "fehlt"])
			else:
				_check(plain != "" and not plain.contains("Mutation"), "%s: Kurztext falsch: %s" % [what, plain])
			box.free()
	# Ein Clip spielt auch ohne Bildschirm und in Schleife
	var info := MinigameRegistry.get_info("sumo_ring")
	var box: HBoxContainer = LoadingClip.create(info, null)
	add_child(box)
	await _frames(3)
	_check(box.player == null or box.player.is_playing(), "Clip spielt nicht")
	_check(box.player == null or box.player.loop, "Clip ohne Schleife")
	box.queue_free()
	await _frames(1)


## Ladescreen mit 12 Spielern in 4 Teams, Rekord und Bestenliste passt auf den Bildschirm.
func _test_overlay() -> void:
	var ids: Array[int] = []
	for i in 12:
		ids.append(i + 1)
		NetworkManager.players[i + 1] = { "name": "Alexandra Mey %02d" % (i + 1), "color": i, "ready": true, "order": i + 1, "cosmetics": {} }
	for id: String in ["mongo_kueche", "tasten_duell", "battle_royale"]:
		for mutation_index in [-1, 0]:
			var info := MinigameRegistry.get_info(id)
			if mutation_index >= info.mutations.size():
				continue
			GameManager.minigame_id = id
			GameManager.mutation_id = info.mutations[mutation_index].id if mutation_index >= 0 else ""
			GameManager.round_index = 1
			GameManager.teams = Teams.make_teams(ids, 4)
			GameManager.record = { "variant": "", "value": 120.0, "name": "Spielerin 1", "date": "2026-12-11" }
			GameManager.board = { "title": "Bestenliste", "entries": [] }
			for i in 5:
				GameManager.board["entries"].append({ "value": 20.0 + i, "name": "Spielerin 2", "date": "2026-12-11" })
			GameManager.phase = GameManager.Phase.INTRO
			var overlay := RoundOverlayScene.instantiate()
			add_child(overlay)
			await _frames(4)
			var what := "Ladescreen %s%s" % [id, "/" + GameManager.mutation_id if GameManager.mutation_id != "" else ""]
			_check(overlay._loading_clip != null and overlay._loading_clip.is_visible_in_tree(), what + ": kein Clip-Block")
			var screen := Rect2(Vector2.ZERO, Vector2(1280, 720)).grow(1.0)
			for node: Control in overlay.find_children("*", "Control", true, false):
				if node.is_visible_in_tree() and (node is Label or node is RichTextLabel or node is VideoStreamPlayer
						or node is PanelContainer):
					_check(screen.encloses(Rect2(node.global_position, node.size)), "%s: ragt hinaus: %s %s %s" % [
							what, node.name, node.global_position, node.size])
			overlay.free()
	GameManager.phase = GameManager.Phase.LOBBY
	GameManager.teams = []
	GameManager.mutation_id = ""
	NetworkManager.players.clear()
