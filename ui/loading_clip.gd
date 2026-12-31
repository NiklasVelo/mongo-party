extends HBoxContainer
## Ladescreen (Intro): links ein kurzer Clip aus einer echten Runde in Schleife, rechts ein, zwei kurze
## Sätze mit farbig markierten Kernpunkten (docs/framework.md, „Lade-Clips“). Mit Mutation zeigt er
## deren eigenen Clip, falls es einen gibt, und immer einen grün markierten Satz zur Mutation.
##
## Clips: zuerst das Vorschauvideo vom Server (Autoload PreviewVideos, Cache unter user://vorschau/), sonst
## assets/ladeclips/<id>.ogv bzw. <id>-<Mutation>.ogv aus dem Spiel (aufnehmen: tools/lade_clips.sh). Fehlt
## beides, steht dort das Bild aus dem Menü „Modi & Mutationen“. Texte: assets/ladeclips/tipps.json (für Team-Varianten unter „teams“);
## fehlt ein Text, steht dort die Beschreibung aus info.tres.
## Auszeichnung in den Texten: *Ziel* gold, {aktion} Taste hellblau (wie Keybinds.fill), ~Gefahr~ rot.

const PadPlay := preload("res://minigames/shared/pad_play.gd")
const MixGuard := preload("res://core/audio_guard.gd")
const TIPS_PATH := "res://assets/ladeclips/tipps.json"
const CLIP_DIR := "res://assets/ladeclips/"
## Größe des Clips im Ladescreen (Aufnahme 960×540, wird verkleinert und bleibt so auch auf großen Bildschirmen scharf).
const CLIP_SIZE := Vector2(400, 225)
const TEXT_WIDTH := 460.0
const WIDE_TEXT_WIDTH := 640.0
const GOAL_COLOR := Color(1, 0.85, 0.35)
const KEY_COLOR := Color(0.55, 0.85, 1.0)
const DANGER_COLOR := Color(1, 0.5, 0.45)
const NOTE_COLOR := Color(0.8, 0.9, 1.0)
const MUTATION_COLOR := Color(0.55, 1.0, 0.45) # wie MutationSplash.GREEN

static var _tips: Dictionary = {}

var player: VideoStreamPlayer = null
var picture: TextureRect = null
var text: RichTextLabel


## Ladescreen-Block für ein Minispiel (mutation darf null sein). notes: weitere Zeilen in kleiner Schrift
## unter dem Kurztext (Steuerung, Emotes), damit sie neben dem Clip stehen statt darunter. in_teams: Die Runde wird in
## Teams gespielt; hat das Minispiel dafür einen eigenen Text, steht der da.
static func create(info: MinigameInfo, mutation: MutationInfo, notes: Array[String] = [], in_teams := false) -> HBoxContainer:
	var box: HBoxContainer = load("res://ui/loading_clip.gd").new()
	box._build(info, mutation, notes, in_teams)
	return box


## Kleiner setzen, wenn der Ladescreen sonst nicht auf den Bildschirm passt: Clip bzw. Bild auf factor
## (≤ 1), Text in kleinerer Schrift und enger.
func compact(factor: float) -> void:
	for node: Control in [player, picture]:
		if node:
			node.custom_minimum_size = (CLIP_SIZE * factor).round()
	text.add_theme_font_size_override("normal_font_size", 19)
	text.add_theme_font_size_override("bold_font_size", 19)
	text.add_theme_constant_override("paragraph_separation", 2)
	text.text = text.text.replace("[font_size=16]", "[font_size=14]")


func _build(info: MinigameInfo, mutation: MutationInfo, notes: Array[String], in_teams: bool) -> void:
	add_theme_constant_override("separation", 18)
	alignment = BoxContainer.ALIGNMENT_CENTER
	var frame := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0, 0, 0, 0.5)
	style.border_color = Color(1, 1, 1, 0.35)
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	frame.add_theme_stylebox_override("panel", style)
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var path := clip_path(info, mutation)
	if path != "":
		player = VideoStreamPlayer.new()
		MixGuard.guard_video(player) # sonst stürzt der Ton-Thread ab und zu beim Schließen des Ladescreens ab
		player.stream = load_stream(path)
		player.expand = true
		player.loop = true
		player.volume_db = -80.0 # Ton hat der Clip keinen, und der Ladescreen hat Musik
		player.autoplay = true
		player.custom_minimum_size = CLIP_SIZE
		player.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.add_child(player)
	else:
		var preview: Texture2D = null
		if mutation:
			preview = info.get_preview(mutation.id)
		if preview == null:
			preview = info.get_preview()
		if preview:
			picture = TextureRect.new()
			picture.texture = preview
			picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			picture.custom_minimum_size = CLIP_SIZE
			frame.add_child(picture)
	if frame.get_child_count() > 0:
		add_child(frame)
	else:
		frame.free()
	text = RichTextLabel.new()
	text.bbcode_enabled = true
	text.fit_content = true
	text.scroll_active = false
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# Lange Steuerung (z. B. Battle Royale) breiter setzen, sonst wird der Ladescreen zu hoch
	var note_chars := 0
	for note in notes:
		note_chars += note.length()
	text.custom_minimum_size.x = (TEXT_WIDTH if note_chars < 160 else WIDE_TEXT_WIDTH) if get_child_count() > 0 else 600.0
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text.add_theme_constant_override("paragraph_separation", 8)
	text.add_theme_font_size_override("normal_font_size", 22)
	text.add_theme_font_size_override("bold_font_size", 22)
	text.text = tip_bbcode(info, mutation, in_teams)
	for note in notes:
		text.text += "\n[font_size=16][color=#%s]%s[/color][/font_size]" % [NOTE_COLOR.to_html(false), note.replace("[", "[lb]")]
	add_child(text)


## Pfad des Clips: mit Mutation deren eigener, sonst der des Minispiels, ohne Clip "". Jeweils zuerst
## das Vorschauvideo vom Server (user://…), dann der Clip im Spiel (res://…), beides zuerst in der eigenen
## Sprache (Server: <Name>_en, Spiel: assets/ladeclips/en/<Name>.ogv).
static func clip_path(info: MinigameInfo, mutation: MutationInfo) -> String:
	var names: Array[String] = [info.id]
	if mutation:
		names.push_front("%s-%s" % [info.id, mutation.id])
	var previews: Node = Engine.get_main_loop().root.get_node_or_null("PreviewVideos") if Engine.get_main_loop() is SceneTree else null
	for video_name in names:
		var plain := "%s%s.ogv" % [CLIP_DIR, video_name]
		var bundled := Languages.localized(plain)
		if Languages.active() != Languages.ORIGINAL:
			var own: String = previews.path_for("%s_%s" % [video_name, Languages.active().to_lower()]) if previews else ""
			if own != "":
				return own
			if bundled != plain:
				return bundled
		var cached: String = previews.path_for(video_name) if previews else ""
		if cached != "":
			return cached
		if ResourceLoader.exists(plain):
			return plain
	return ""


## Clip laden: aus dem Spiel als Ressource, aus dem Cache (user://) direkt als Theora-Datei.
static func load_stream(path: String) -> VideoStream:
	if path.begins_with("res://"):
		return load(path)
	var stream := VideoStreamTheora.new()
	stream.file = path
	return stream


## Der Text neben dem Clip als BBCode (Tasten schon eingesetzt).
static func tip_bbcode(info: MinigameInfo, mutation: MutationInfo, in_teams := false) -> String:
	var lines: Array[String] = []
	if mutation == null or not mutation.replaces_description:
		var team_tip := team_tip_source(info.id) if in_teams else ""
		lines.append(markup(team_tip if team_tip != "" else tip_source(info.id, info.description)))
	if mutation:
		var line := tip_source(info.id + "/" + mutation.id, mutation.description)
		lines.append("[color=#%s]%s[/color] %s" % [MUTATION_COLOR.to_html(false), Loc.t("Mutation „%s“:") % Loc.t(mutation.title), markup(line)])
	return "\n".join(lines)


## Kurztext aus tipps.json (Schlüssel: Minispiel-ID oder „ID/Mutation“), sonst fallback.
static func tip_source(key: String, fallback: String) -> String:
	var tips := load_tips()
	var group: Dictionary = tips.get("mutationen" if key.contains("/") else "modi", {})
	return Loc.t(PadPlay.text(str(group.get(key, fallback))))


## Eigener Kurztext für Runden in Teams, "" = keiner.
static func team_tip_source(id: String) -> String:
	var text_id := str((load_tips().get("teams", {}) as Dictionary).get(id, ""))
	return Loc.t(text_id) if text_id != "" else ""


static func load_tips() -> Dictionary:
	if _tips.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(TIPS_PATH))
		_tips = parsed if parsed is Dictionary else { "modi": {}, "mutationen": {} }
	return _tips


## *Ziel* → gold, ~Gefahr~ → rot, {aktion} → Belegung in Hellblau. Eckige Klammern im Text werden
## nicht als BBCode gelesen.
static func markup(source: String) -> String:
	var result := ""
	var goal := false
	var danger := false
	var i := 0
	while i < source.length():
		var c := source[i]
		if c == "*":
			goal = not goal
			result += "[color=#%s]" % GOAL_COLOR.to_html(false) if goal else "[/color]"
		elif c == "~":
			danger = not danger
			result += "[color=#%s]" % DANGER_COLOR.to_html(false) if danger else "[/color]"
		elif c == "{" and source.find("}", i) > i:
			var end := source.find("}", i)
			var key := Keybinds.fill(source.substr(i, end - i + 1))
			result += "[color=#%s]%s[/color]" % [KEY_COLOR.to_html(false), key.replace("[", "[lb]")]
			i = end
		elif c == "[":
			result += "[lb]"
		else:
			result += c
		i += 1
	return result
