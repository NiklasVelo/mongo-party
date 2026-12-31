extends CheckButton
## Schalter „Port automatisch freigeben“: Hauptmenü und „Mein Server“ in der Serverliste. Gilt fürs nächste Hosten.

const GROUP := &"upnp_switch"


func _init() -> void:
	text = "Beim Hosten Port im Router freigeben (UPnP)"
	tooltip_text = "Damit andere über das Internet beitreten können. Beim Beenden wird die Freigabe zurückgenommen. Ab Werk aus."
	add_theme_font_size_override("font_size", 14)
	add_to_group(GROUP)
	toggled.connect(_on_toggled)


func _ready() -> void:
	set_pressed_no_signal(Settings.upnp_wanted())


func _on_toggled(on: bool) -> void:
	Settings.set_upnp(on)
	get_tree().call_group(GROUP, "set_pressed_no_signal", on)
