extends PanelContainer
## Stand der Mongo-Münzen oben rechts in Hauptmenü und Lobby. Münzen aus Stufen, die man im
## Battle Pass noch nicht abgeholt hat, zählen erst nach dem Abholen mit; dann läuft die Zahl hoch.

const CoinIcon := preload("res://ui/coin_icon.gd")

var _label: Label
var _shown := 0.0
var _tween: Tween


func _ready() -> void:
	z_index = 1 # auch über dem abgedunkelten Menü hinter dem Battle Pass lesbar
	tooltip_text = "Mongo-Münzen aus dem Battle Pass. Kaufen kann man damit noch nichts."
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.13, 0.13, 0.17, 0.92)
	style.border_color = Color(1.0, 0.82, 0.2, 0.6)
	style.set_border_width_all(2)
	style.set_corner_radius_all(20)
	style.content_margin_left = 8
	style.content_margin_right = 16
	style.content_margin_top = 4
	style.content_margin_bottom = 4
	add_theme_stylebox_override("panel", style)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	row.add_child(CoinIcon.new())
	_label = Label.new()
	_label.add_theme_font_size_override("font_size", 20)
	_label.add_theme_color_override("font_color", Color(1.0, 0.82, 0.2))
	row.add_child(_label)
	_show(CosmeticProgress.get_claimed_coins())
	set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 12)
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	CosmeticProgress.changed.connect(_on_changed)


func _on_changed() -> void:
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_method(_show, _shown, float(CosmeticProgress.get_claimed_coins()), 0.6)


func _show(coins: float) -> void:
	_shown = coins
	_label.text = "%d Mongo-Münzen" % roundi(coins)
