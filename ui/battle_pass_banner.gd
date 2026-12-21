extends CanvasLayer
## Hinweis nach einer gespielten Runde oder Partie, oben links: Der Battle Pass fährt herein, die
## Leiste wächst um die gewonnenen EP. Ist eine Stufe voll, leuchtet das Feld auf, Funken sprühen
## und die Belohnung springt heraus („Im Battle Pass abholen“). Danach fährt es wieder hinaus.

const BattlePass := preload("res://core/battle_pass/battle_pass.gd")
const CosmeticThumbs := preload("res://ui/cosmetic_thumbs.gd")
const CoinIcon := preload("res://ui/coin_icon.gd")
const Reveal := preload("res://ui/battle_pass_reveal.gd")
const TitleFont := preload("res://assets/fonts/title_font.tres")

const WIDTH := 430.0
const MARGIN := 20.0
const GROW_TIME := 1.3
const CHEER_TIME := 2.2
const HOLD_TIME := 1.6
const GREEN := Color(0.4, 0.9, 0.5)
const GOLD := Color(1.0, 0.82, 0.2)

## Läuft gerade ein Hinweis?
var playing := false
## Zuletzt gefeierte Stufe (zum Testen)
var last_tier := 0

var _thumbs: CosmeticThumbs
var _panel: PanelContainer
var _style: StyleBoxFlat
var _title: Label
var _gain: Label
var _bar: ProgressBar
var _info: Label
var _icon: Control
var _glow: Reveal.Glow
var _sparks: Reveal.Sparks
var _shown := 0.0 # angezeigte EP
var _target := 0


func _ready() -> void:
	layer = 58 # über den Screens, unter der Freischalt-Meldung
	visible = false
	_thumbs = CosmeticThumbs.new()
	add_child(_thumbs)
	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.custom_minimum_size = Vector2(WIDTH, 104)
	_style = StyleBoxFlat.new()
	_style.bg_color = Color(0.16, 0.07, 0.28, 0.95)
	_style.border_color = GREEN
	_style.set_border_width_all(3)
	_style.set_corner_radius_all(10)
	_style.set_content_margin_all(12)
	_panel.add_theme_stylebox_override("panel", _style)
	add_child(_panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_panel.add_child(row)
	_icon = Control.new()
	_icon.custom_minimum_size = Vector2(84, 76)
	row.add_child(_icon)
	var lines := VBoxContainer.new()
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lines.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(lines)
	var top := HBoxContainer.new()
	lines.add_child(top)
	_title = _label(22, GOLD)
	_title.add_theme_font_override("font", TitleFont)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_title)
	_gain = _label(18, GREEN)
	top.add_child(_gain)
	_bar = ProgressBar.new()
	_bar.show_percentage = false
	_bar.step = 0.01
	_bar.custom_minimum_size.y = 16
	var fill := StyleBoxFlat.new()
	fill.bg_color = GREEN.darkened(0.1)
	fill.set_corner_radius_all(6)
	_bar.add_theme_stylebox_override("fill", fill)
	lines.add_child(_bar)
	_info = _label(14, Color(0.9, 0.9, 1.0))
	_info.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	lines.add_child(_info)
	_glow = Reveal.Glow.new()
	_add_effect(_glow)
	_sparks = Reveal.Sparks.new()
	_add_effect(_sparks)


## Von from bis to EP wachsen lassen. Kommt während des Hinweises noch etwas dazu (Partie nach
## der letzten Runde), wächst die Leiste einfach weiter.
func show_gain(from: int, to: int) -> void:
	if to <= from:
		return
	_target = to
	if not playing:
		_shown = from
		_play()


func _play() -> void:
	playing = true
	var start := int(_shown)
	var tier := BattlePass.tier_for_xp(start)
	_show_tier(tier)
	_show_xp(_shown)
	_gain.text = ""
	_panel.scale = Vector2.ONE
	_panel.position = Vector2(-WIDTH - 40.0, MARGIN)
	visible = true
	await _slide(MARGIN, Tween.TRANS_BACK, Tween.EASE_OUT)
	while int(_shown) < _target:
		_gain.text = "+%d EP" % (_target - start)
		var goal := mini(_target, BattlePass.xp_for_tier(tier + 1))
		var grow := create_tween()
		grow.tween_method(_grow_step, _shown, float(goal), GROW_TIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		await grow.finished
		_shown = goal
		if goal == BattlePass.xp_for_tier(tier + 1):
			tier += 1
			await _cheer(tier)
			_show_tier(tier)
			_show_xp(_shown)
		if int(_shown) >= _target:
			await _wait(HOLD_TIME) # kommt in der Zeit noch etwas dazu, geht es weiter
	await _slide(-WIDTH - 40.0, Tween.TRANS_BACK, Tween.EASE_IN)
	visible = false
	playing = false
	if int(_shown) < _target: # kam beim Hinausfahren dazu
		_play()


## Stufe erreicht: aufleuchten, Funken, Belohnung springt heraus.
func _cheer(tier: int) -> void:
	last_tier = tier
	var cosmetic := BattlePass.reward_cosmetic(tier)
	var color := cosmetic.rarity_color() if cosmetic else GOLD
	_title.text = "Bonusstufe!" if tier > BattlePass.TIERS else "Stufe %d erreicht!" % tier
	_info.text = "%s: im Battle Pass abholen!" % BattlePass.reward_text(tier)
	_info.add_theme_color_override("font_color", color)
	_style.border_color = color
	Sfx.play("fund", -4.0)
	var rect := _panel.get_global_rect()
	_glow.rect = rect
	_glow.color = color
	_sparks.burst(rect.position + _icon.position + Vector2(50, 50), color, 90, 480.0)
	_sparks.burst(Vector2(rect.end.x - 20.0, rect.get_center().y), GREEN, 50, 380.0)
	var flash := create_tween()
	for i in 2:
		flash.tween_property(_glow, "strength", 0.8, 0.18)
		flash.tween_property(_glow, "strength", 0.0, 0.4)
	_icon.pivot_offset = _icon.size / 2.0
	var jump := create_tween()
	jump.tween_property(_icon, "scale", Vector2.ONE * 1.6, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	jump.tween_property(_icon, "scale", Vector2.ONE, 0.7).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	var bounce := create_tween()
	bounce.tween_property(_panel, "scale", Vector2.ONE * 1.12, 0.15)
	bounce.tween_property(_panel, "scale", Vector2.ONE, 0.5).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	await _wait(CHEER_TIME)


## Nach Stufe tier: Leiste bis zur nächsten, mit deren Belohnung als Bild.
func _show_tier(tier: int) -> void:
	_title.text = "Battle Pass"
	_info.text = "Nächste Stufe: " + BattlePass.reward_text(tier + 1)
	_info.add_theme_color_override("font_color", Color(0.9, 0.9, 1.0))
	_style.border_color = GREEN
	_bar.min_value = 0.0
	_bar.max_value = BattlePass.tier_cost(tier + 1)
	_bar.set_meta(&"start", BattlePass.xp_for_tier(tier))
	for child in _icon.get_children():
		_icon.remove_child(child)
		child.queue_free()
	var cosmetic := BattlePass.reward_cosmetic(tier + 1)
	var picture: Control
	if cosmetic:
		var rect := TextureRect.new()
		rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_thumbs.fill(rect, cosmetic, false, cosmetic.slot)
		picture = rect
	else:
		var coin := CoinIcon.new()
		coin.big = true # großes Bild: Gold mit laufendem Shader
		picture = coin
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icon.add_child(picture)
	picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 0 if cosmetic else 8)


func _show_xp(xp: float) -> void:
	_shown = xp
	_bar.value = xp - float(_bar.get_meta(&"start", 0))


func _grow_step(xp: float) -> void:
	_show_xp(xp)
	if randf() < 0.5:
		var rect := _bar.get_global_rect()
		_sparks.burst(rect.position + Vector2(rect.size.x * _bar.value / _bar.max_value, rect.size.y / 2.0), GREEN, 2, 150.0)


func _slide(x: float, trans: Tween.TransitionType, easing: Tween.EaseType) -> void:
	var tween := create_tween()
	tween.tween_property(_panel, "position:x", x, 0.45).set_trans(trans).set_ease(easing)
	await tween.finished


func _wait(seconds: float) -> void:
	var tween := create_tween()
	tween.tween_interval(seconds)
	await tween.finished


func _add_effect(effect: Control) -> void:
	effect.material = Reveal.additive()
	effect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _label(font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label
