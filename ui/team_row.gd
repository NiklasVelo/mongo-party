extends "res://ui/rank_row.gd"
## Zeile eines festen Teams (Team-Modus) in Ergebnis, Zwischenstand und Wartebildschirm: Medaille, Teamname und
## Punkte wie in rank_row.gd, darunter die Mitglieder mit Gesicht, drei nebeneinander.

const Teams := preload("res://core/teams.gd")
const PlayerColors := preload("res://core/player_colors.gd")
const PER_LINE := 3
const VALUE_WIDTH := 150.0

## Kleine Zeile unter den Punkten (Durchschnitt).
var note_label: Label


## members: [{ name, color, connected?, place? }]. show_places: Platz jedes Mitglieds vor dem Namen (nach Solo-Minispielen).
func setup_team(team: int, members: Array, row_size: Vector2, faces: FaceThumbs, show_places := false) -> void:
	var active := members.any(func(m: Dictionary) -> bool: return m.get("connected", true) and m.get("place", 1) > 0)
	setup("", Teams.fixed_color(team), row_size, null, active)
	name_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_INHERIT # Teamnamen werden übersetzt, Spielernamen nicht
	var ids: Array = members.map(func(m: Dictionary) -> int: return id_of(m["name"]))
	if ids.has(NetworkManager.local_id()):
		mark_own()
	var lines := maxi(1, ceili(members.size() / float(PER_LINE)))
	var left := _head() + 24.0
	var title_height := minf(38.0, size.y * 0.42)
	name_label.text = Teams.fixed_name(team)
	name_label.add_theme_font_override("font", PartyTheme.TitleFont)
	name_label.add_theme_font_size_override("font_size", int(title_height * 0.68))
	name_label.add_theme_color_override("font_color", color.lightened(0.25))
	var line_height := minf(28.0, (size.y - title_height - 8.0) / lines)
	var top := (size.y - title_height - line_height * lines) / 2.0
	name_label.position = Vector2(left, top)
	name_label.size = Vector2(size.x - left - VALUE_WIDTH, title_height)
	var cell := (size.x - left - VALUE_WIDTH) / PER_LINE
	for i in members.size():
		var m: Dictionary = members[i]
		var at := Vector2(left + (i % PER_LINE) * cell, top + title_height + (i / PER_LINE) * line_height)
		_add_member(m, ids[i], Rect2(at, Vector2(cell - 6.0, line_height)), faces, show_places)
	value_label.position.y = 0.0
	note_label = PartyTheme.text("", 15, PartyTheme.SOFT)
	note_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	note_label.position = Vector2(size.x - VALUE_WIDTH - 16.0, size.y * 0.5 + 16.0)
	note_label.size = Vector2(VALUE_WIDTH, 22)
	add_child(note_label)


func _add_member(m: Dictionary, id: int, area: Rect2, faces: FaceThumbs, show_places: bool) -> void:
	var here: bool = m.get("connected", true) and m.get("place", 1) > 0
	var face_size := area.size.y - 2.0
	if id != 0 and faces:
		var face := TextureRect.new()
		face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		face.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		face.mouse_filter = Control.MOUSE_FILTER_IGNORE
		face.position = area.position + Vector2(0, 1)
		face.size = Vector2.ONE * face_size
		add_child(face)
		faces.fill(face, id)
	var text: String = m["name"]
	if show_places:
		text = ("%d. %s" % [m["place"], text]) if m["place"] > 0 else "– " + text
	var label := PartyTheme.text(text, int(clampf(area.size.y * 0.6, 11.0, 17.0)), PlayerColors.get_color(m["color"]).lightened(0.45))
	Loc.raw(label)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.position = area.position + Vector2(face_size + 6.0, 0)
	label.size = Vector2(area.size.x - face_size - 6.0, area.size.y)
	label.modulate.a = 1.0 if here else 0.45
	add_child(label)
