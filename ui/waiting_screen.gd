extends Control
## Wer während einer Runde beitritt, wartet hier statt vor einem grauen Kasten: Die eigene Figur steht groß
## auf der Partybühne (Klick = Sprung mit Konfetti), links läuft der Clip des Spiels, das die anderen gerade
## spielen, darunter der Zwischenstand und wechselnde Tipps zu anderen Minispielen.
## Der Ring oben rechts zeigt, wie lange die Runde höchstens noch dauert.

const GlassShader := preload("res://core/shaders/glass.gdshader")
const RankRow := preload("res://ui/rank_row.gd")
const TeamRow := preload("res://ui/team_row.gd")
const FaceThumbs := preload("res://ui/face_thumbs.gd")
const TimeRing := preload("res://ui/time_ring.gd")
const LoadingClip := preload("res://ui/loading_clip.gd")
const PlayerColors := preload("res://core/player_colors.gd")
const MinigameRegistry := preload("res://core/minigame_registry.gd")

const MenuPad := preload("res://ui/menu_pad.gd")

const LEFT := 44.0
const WIDTH := 730.0
const TIP_TIME := 7.0
const HOP_TIME := 0.62

var _time := 0.0
var _glass := ShaderMaterial.new()
var _stage: PartyBackground
var _title: Label
var _dots: Label
var _tip: RichTextLabel
var _tip_bar: ColorRect
var _tip_material := ShaderMaterial.new()
var _tips: Array[MinigameInfo] = []
var _tip_index := -1
var _tip_left := 0.0
var _hops := 0
var _hop_age := 9.0
var _hop_base := 0.1
var _hop_label: Label
var _table := Control.new()
var _faces := FaceThumbs.new()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage = PartyBackground.new()
	_stage.lineup_offset = Vector3(4.7, 0, 0)
	add_child(_stage)
	var me := NetworkManager.local_id()
	_stage.show_self(NetworkManager.get_player_name(me), NetworkManager.get_player_color(me), NetworkManager.get_player_cosmetics(me))
	var back := ColorRect.new()
	_glass.shader = GlassShader
	_glass.set_shader_parameter(&"cover_from", 0.56)
	_glass.set_shader_parameter(&"cover_to", 0.7)
	_glass.set_shader_parameter(&"darkness", 0.66)
	back.material = _glass
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	add_child(_faces)
	_build_text()
	_build_game()
	_table.position = Vector2(LEFT, 438)
	_table.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_table)
	_build_table()
	NetworkManager.players_changed.connect(_build_table)
	_build_tips()
	var ring := TimeRing.new()
	var info := GameManager.get_current_info()
	ring.total = info.max_duration if info else 120.0
	ring.urgent = 0.0
	add_child(ring)
	var ring_hint := PartyTheme.text("höchstens noch", 14)
	ring_hint.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	ring_hint.offset_left = -250
	ring_hint.offset_right = -110
	ring_hint.offset_top = 58
	ring_hint.offset_bottom = 80
	ring_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(ring_hint)
	_build_hop()
	Sfx.play("item_da", -8.0, 0.0, self)


func _build_text() -> void:
	var hello := PartyTheme.title(tr("Schön, dass du da bist, %s!") % NetworkManager.get_player_name(NetworkManager.local_id()), 24, Color.WHITE)
	hello.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	hello.position = Vector2(LEFT, 62)
	add_child(hello)
	_title = PartyTheme.title("GLEICH GEHT’S LOS", 58)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_title.position = Vector2(LEFT, 92)
	add_child(_title)
	PartyTheme.drop_in(_title, 0.1)
	_dots = PartyTheme.title("", 58)
	_dots.position = Vector2(LEFT + _title.get_combined_minimum_size().x + 4.0, 92)
	add_child(_dots)
	var last := GameManager.round_index >= GameManager.rounds_total
	var line := PartyTheme.text((tr("Runde %d von %d läuft. Danach kommt die Siegerehrung, dann die neue Lobby.") if last
			else tr("Runde %d von %d läuft. In der nächsten spielst du mit.")) % [GameManager.round_index, GameManager.rounds_total], 20)
	line.position = Vector2(LEFT, 160)
	add_child(line)


## Clip und Kurztext des laufenden Minispiels in einer Karte mit Leuchtrahmen.
func _build_game() -> void:
	var info := GameManager.get_current_info()
	if info == null:
		return
	var card := PanelContainer.new()
	card.position = Vector2(LEFT, 200)
	card.custom_minimum_size = Vector2(WIDTH, 0)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(card)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	card.add_child(margin)
	var clip: HBoxContainer = LoadingClip.create(info, GameManager.get_current_mutation(), [], not GameManager.teams.is_empty())
	clip.alignment = BoxContainer.ALIGNMENT_BEGIN
	clip.compact(0.86)
	clip.text.custom_minimum_size.x = WIDTH - LoadingClip.CLIP_SIZE.x * 0.86 - 50.0
	clip.text.text = "[font_size=26][color=#%s]%s[/color][/font_size]\n%s" % [PartyTheme.GOLD.to_html(false), tr(info.title), clip.text.text]
	margin.add_child(clip)
	PartyTheme.glow(card, PartyTheme.VIOLET, 0.6)


## Zwischenstand in zwei Spalten.
func _build_table() -> void:
	for child in _table.get_children():
		child.queue_free()
	if GameManager.team_match:
		_build_team_table()
		return
	var entries: Array = GameManager.standings.filter(func(s: Dictionary) -> bool: return s["connected"])
	var per_column := ceili(entries.size() / 2.0) if entries.size() > 4 else entries.size()
	var width := (WIDTH - 14.0) / 2.0
	var height := minf(38.0, 188.0 / maxi(per_column, 1) - 5.0)
	var place := 0
	var last_total := -1
	var best := 1.0
	for i in entries.size():
		var s: Dictionary = entries[i]
		if s["total"] != last_total:
			place = i + 1
			last_total = s["total"]
		best = maxf(best, s["total"])
		var row := RankRow.new()
		row.setup(s["name"], PlayerColors.get_color(s["color"]), Vector2(width, height), _faces)
		row.place = place
		row.share = s["total"] / best
		row.value_label.text = str(s["total"])
		_table.add_child(row)
		row.target_position = Vector2((i / per_column) * (width + 14.0), (i % per_column) * (height + 5.0))
		row.position = row.target_position + Vector2(-WIDTH - i * 60.0, 0)


## Team-Modus: bis zu vier Teams, zwei nebeneinander.
func _build_team_table() -> void:
	var teams := GameManager.team_standings
	var row_size := Vector2((WIDTH - 14.0) / 2.0, 89.0)
	var best := maxf(1.0, teams[0]["total"] if not teams.is_empty() else 0)
	for i in teams.size():
		var t: Dictionary = teams[i]
		var row := TeamRow.new()
		row.setup_team(t["team"], t["members"], row_size, _faces)
		row.place = 1 + teams.filter(func(other: Dictionary) -> bool: return other["total"] > t["total"]).size()
		row.share = t["total"] / best
		row.value_label.text = str(t["total"])
		_table.add_child(row)
		row.target_position = Vector2((i % 2) * (row_size.x + 14.0), (i / 2) * (row_size.y + 7.0))
		row.position = row.target_position + Vector2(-WIDTH - i * 60.0, 0)


func _build_tips() -> void:
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", PartyTheme.box(Color(PartyTheme.INK, 0.6), Color(PartyTheme.GOLD, 0.3), 1, 10, 14, 5))
	frame.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	frame.offset_left = LEFT
	frame.offset_right = LEFT + WIDTH
	frame.offset_top = -84
	frame.offset_bottom = -24
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(frame)
	_tip = RichTextLabel.new()
	_tip.bbcode_enabled = true
	_tip.scroll_active = false
	_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tip.add_theme_font_size_override("normal_font_size", 15)
	_tip.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	frame.add_child(_tip)
	_tip_material.shader = preload("res://core/shaders/shine_bar.gdshader")
	_tip_material.set_shader_parameter(&"radius", 2.0)
	_tip_bar = ColorRect.new()
	_tip_bar.material = _tip_material
	_tip_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tip_bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_tip_bar.offset_left = LEFT
	_tip_bar.offset_top = -19
	_tip_bar.offset_bottom = -15
	add_child(_tip_bar)
	for info: MinigameInfo in MinigameRegistry.all_infos():
		if info.id != GameManager.minigame_id:
			_tips.append(info)
	_tips.shuffle()
	_next_tip()


func _next_tip() -> void:
	if _tips.is_empty():
		return
	_tip_index = (_tip_index + 1) % _tips.size()
	_tip_left = TIP_TIME
	var info := _tips[_tip_index]
	_tip.text = "[color=#%s]%s:[/color] %s" % [PartyTheme.GOLD.to_html(false), tr(info.title),
			LoadingClip.markup(LoadingClip.tip_source(info.id, info.description))]
	_tip.modulate.a = 0.0
	_tip.create_tween().tween_property(_tip, "modulate:a", 1.0, 0.4)


## Unsichtbares Feld über der Figur: Klick lässt sie springen.
func _build_hop() -> void:
	var area := Control.new()
	area.anchor_left = 0.64
	area.anchor_right = 0.96
	area.anchor_top = 0.25
	area.anchor_bottom = 0.95
	area.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	area.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			_hop(area.position + event.position)
		elif event.is_action_pressed("ui_accept"):
			_hop(area.position + area.size / 2.0))
	MenuPad.reach(area)
	add_child(area)
	_hop_label = PartyTheme.title("Klick mich!", 26, Color.WHITE)
	_hop_label.anchor_left = 0.62
	_hop_label.anchor_right = 0.98
	_hop_label.anchor_top = 0.9
	_hop_label.anchor_bottom = 0.95
	add_child(_hop_label)


func _hop(at: Vector2) -> void:
	_hops += 1
	if _hop_age > HOP_TIME * 0.7:
		_hop_age = 0.0
	_hop_label.text = Loc.n("%d Sprung", "%d Sprünge", _hops) % _hops
	PartyTheme.pop(_hop_label, 1.35, 0.3)
	PartyTheme.burst(self, at, Vector2(8, 8), NetworkManager.get_player_color(NetworkManager.local_id()), 24)
	Sfx.play("item", -12.0, 0.0, self, 0.9 + minf(_hops % 12, 11.0) * 0.05)


func _process(delta: float) -> void:
	_time += delta
	_glass.set_shader_parameter(&"aspect", size.x / maxf(size.y, 1.0))
	_dots.text = ".".repeat(int(_time * 2.0) % 4)
	_tip_left -= delta
	if _tip_left <= 0.0:
		_next_tip()
	_tip_bar.size.x = maxf(WIDTH * _tip_left / TIP_TIME, 1.0)
	_tip_material.set_shader_parameter(&"rect_size", _tip_bar.size)
	_hop_age += delta
	var figure := _stage.own_figure()
	if figure:
		var p := clampf(_hop_age / HOP_TIME, 0.0, 1.0)
		figure.position.y = _hop_base + sin(p * PI) * 1.1
		# Jeder dritte Sprung mit Drehung
		figure.rotation.y = PI + (TAU * p if _hops % 3 == 0 and _hops > 0 and p < 1.0 else 0.0)
		figure.anim = "jump" if p < 1.0 else ("cheer" if _hop_age < 1.6 else "idle")
