extends PanelContainer
## Stand der Mongo-Münzen oben rechts in Hauptmenü und Lobby. Münzen aus Stufen, die man im
## Battle Pass noch nicht abgeholt hat, zählen erst nach dem Abholen mit; dann läuft die Zahl hoch.

const CoinIcon := preload("res://ui/coin_icon.gd")
const TitleFont := preload("res://assets/fonts/title_font.tres")
const GOLD := Color(1.0, 0.82, 0.2)

var _label: Label
var _shown := 0.0
var _tween: Tween


func _ready() -> void:
	z_index = 1 # auch über dem abgedunkelten Menü hinter dem Battle Pass lesbar
	tooltip_text = "Deine Mongo-Münzen (aus dem Battle Pass). Ausgeben im Shop."
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.16, 0.1, 0.03, 0.92)
	style.border_color = Color(GOLD, 0.85)
	style.set_border_width_all(2)
	style.border_width_bottom = 3 # leicht erhaben wie eine Plakette
	style.set_corner_radius_all(19)
	style.shadow_color = Color(GOLD, 0.18)
	style.shadow_size = 6
	style.content_margin_left = 5
	style.content_margin_right = 16
	style.content_margin_top = 3
	style.content_margin_bottom = 3
	add_theme_stylebox_override("panel", style)
	custom_minimum_size.y = 38
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	var coin := CoinIcon.new()
	coin.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(coin)
	_label = Label.new()
	_label.add_theme_font_override("font", TitleFont)
	_label.add_theme_font_size_override("font_size", 22)
	_label.add_theme_color_override("font_color", GOLD)
	_label.add_theme_color_override("font_outline_color", Color(0.3, 0.15, 0.0))
	_label.add_theme_constant_override("outline_size", 5)
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.size_flags_vertical = Control.SIZE_FILL
	_label.custom_minimum_size.x = 40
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
	_label.text = _group(roundi(coins))


## 12500 -> „12.500“
static func _group(value: int) -> String:
	var digits := str(absi(value))
	var out := ""
	while digits.length() > 3:
		out = "." + digits.right(3) + out
		digits = digits.left(digits.length() - 3)
	return ("-" if value < 0 else "") + digits + out
