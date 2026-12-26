extends CanvasLayer
## Schild „schlechte Verbindung“ während einer Runde: bei einem selbst und mit den Namen der anderen Betroffenen, aber nie,
## wo sie sind. Es steht für die kurze Zeit genau auf der Rundenanzeige oben links (HudKit.BELOW_ROUND), denn dort ist in jedem
## Minispiel Platz. Wer gemeint ist, sagt core/connection_watch.gd.

const HudKit := preload("res://minigames/shared/hud_kit.gd")
const AT := Vector2(12.0, 10.0)
const MAX_WIDTH := 480.0

var _panel: PanelContainer
var _text: Label


func _ready() -> void:
	layer = 11 # über der Rundenanzeige (Main/UI ist 10)
	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_theme_stylebox_override("panel", PartyTheme.box(Color(PartyTheme.NIGHT, 1.0), ConnectionIcon.BAD, 1, 10, 10, 3))
	add_child(_panel)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	_panel.add_child(row)
	var icon := TextureRect.new()
	icon.texture = ConnectionIcon.texture()
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(22, 22)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(icon)
	_text = Label.new()
	_text.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED # enthält Namen
	_text.add_theme_font_size_override("font_size", 17)
	row.add_child(_text)
	NetworkManager.connection_watch.changed.connect(_refresh)
	GameManager.state_changed.connect(_refresh)
	_refresh()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh()


func _refresh() -> void:
	var bad := NetworkManager.connection_watch.bad_players()
	_panel.visible = GameManager.phase == GameManager.Phase.PLAYING and not bad.is_empty()
	if not _panel.visible:
		return
	var text := tr("Deine Verbindung ist schlecht")
	if bad[0] != NetworkManager.local_id():
		text = tr("Schlechte Verbindung: %s") % ", ".join(bad.map(NetworkManager.get_player_name))
	var font := _text.get_theme_font("font")
	_text.text = HudKit.Draw.fit(text, font, 17, MAX_WIDTH - 60.0)
	# Die Rundenanzeige ganz verdecken, sonst stünden zwei Schriften ineinander
	var under := get_tree().get_first_node_in_group(HudKit.ROUND_GROUP) as Control
	var rect := under.get_global_rect() if under and under.is_visible_in_tree() else Rect2(AT, Vector2.ZERO)
	_panel.position = rect.position
	_panel.custom_minimum_size = rect.size
	_panel.reset_size()
