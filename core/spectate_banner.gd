extends CanvasLayer
## Kleine Anzeige oben in der Mitte: „Du schaust zu: <Name>“. Minispiele rufen
## Minigame.show_spectating(id) in jedem Frame auf, in dem sie jemandem folgen; ohne
## Auffrischung blendet sich die Anzeige nach kurzer Zeit selbst aus. Stehen oben in der Mitte schon Uhr oder
## Spielerköpfe aus dem HudKit oder Schilder der Gruppe HudKit.TOP_GROUP, rückt sie darunter.

const HudKit := preload("res://minigames/shared/hud_kit.gd")
const TOP_Y := 62.0

var _label: Label
var _panel: PanelContainer
var _until := 0


func _ready() -> void:
	layer = 5
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.position.y = TOP_Y
	_panel = panel
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(PartyTheme.NIGHT, 0.75)
	style.border_color = Color(PartyTheme.VIOLET, 0.6)
	style.set_border_width_all(2)
	style.set_corner_radius_all(14)
	style.content_margin_left = 16
	style.content_margin_right = 16
	style.content_margin_top = 4
	style.content_margin_bottom = 4
	panel.add_theme_stylebox_override("panel", style)
	add_child(panel)
	_label = Label.new()
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.add_theme_font_size_override("font_size", 22)
	panel.add_child(_label)
	visible = false


func show_name(text: String, color: Color) -> void:
	_label.text = tr("Du schaust zu:  %s") % text
	_label.add_theme_color_override("font_color", color)
	_until = Time.get_ticks_msec() + 250
	visible = true
	_panel.position.y = _free_y()


## Platz auf dem Bildschirm (leer, wenn ausgeblendet). Aus dem Text gerechnet: Der Kasten selbst wächst erst im nächsten Bild mit.
func rect() -> Rect2:
	if not visible:
		return Rect2()
	var need := _panel.get_combined_minimum_size()
	return Rect2((_panel.get_viewport_rect().size.x - need.x) / 2.0, _panel.position.y, need.x, need.y)


func _process(_delta: float) -> void:
	if visible and Time.get_ticks_msec() > _until:
		visible = false


func _free_y() -> float:
	var kit := get_parent().get_node_or_null(^"HudKit") as HudKit.Layer
	var free := maxf(TOP_Y, kit.top_edge() + 6.0) if kit and kit.visible else TOP_Y
	for board: Control in get_tree().get_nodes_in_group(HudKit.TOP_GROUP):
		if get_parent().is_ancestor_of(board) and board.is_visible_in_tree():
			free = maxf(free, board.get_global_rect().end.y + 6.0)
	return free
