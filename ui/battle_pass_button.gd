extends Button
## Knopf „Battle Pass“ für Hauptmenü und Lobby: öffnet das Fenster über dem Screen und zeigt, wie
## viele Belohnungen dort zum Abholen liegen. Solange welche warten, pulsiert er.

const BattlePassPanel := preload("res://ui/battle_pass_panel.gd")

## Darüber öffnet sich das Fenster.
var screen: Control
var _pulse: Tween


func _init(new_screen: Control) -> void:
	screen = new_screen
	pressed.connect(func() -> void: screen.add_child(BattlePassPanel.new()))


func _ready() -> void:
	CosmeticProgress.changed.connect(_refresh)
	_refresh()


func _refresh() -> void:
	var waiting := CosmeticProgress.unclaimed_tiers().size()
	text = "Battle Pass" if waiting == 0 else tr("Battle Pass (%d abholen!)") % waiting
	if waiting > 0:
		add_theme_color_override("font_color", Color(1.0, 0.82, 0.2))
	else:
		remove_theme_color_override("font_color")
	if waiting > 0 and _pulse == null:
		_pulse = create_tween().set_loops()
		_pulse.tween_property(self, "self_modulate", Color(1.7, 1.5, 0.9), 0.5).set_trans(Tween.TRANS_SINE)
		_pulse.tween_property(self, "self_modulate", Color.WHITE, 0.5).set_trans(Tween.TRANS_SINE)
	elif waiting == 0 and _pulse != null:
		_pulse.kill()
		_pulse = null
		self_modulate = Color.WHITE
