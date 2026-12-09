class_name PartyBackground
extends TextureRect
## Vorgerendertes Hintergrundbild (Lobby, Zwischenstand), leicht abgedunkelt,
## damit die Panels darauf gut lesbar bleiben. Neu erzeugen mit tools/render_background.tscn.

const IMAGE := preload("res://assets/backgrounds/party.png")


func _init() -> void:
	texture = IMAGE
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	modulate = Color(0.72, 0.72, 0.78)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
