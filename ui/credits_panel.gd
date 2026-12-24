extends CenterContainer
## Credits-Fenster (aus den Einstellungen): Namens- und Lizenzangaben, die fremde Werke verlangen.
## Neuer Eintrag: eine Zeile in ENTRIES. Schließen gibt closed, danach zeigt sich der Aufrufer wieder.

signal closed

## [Überschrift, Text]. Die Angaben zu den Klängen stehen so auch in assets/musik/QUELLE.txt und assets/sounds/QUELLEN.md.
const ENTRIES := [ # loc
	["Stimme in Spelling Bee", "Künstlich erzeugt: Eine Computerstimme liest die Wörter vor.\nErzeugt mit Supertonic 3 (Stimme M1), Copyright © 2026 Supertone Inc.\nModell unter der Lizenz BigScience Open RAIL-M: huggingface.co/supertone-oss-archive/supertonic-3"],
	["Klavier in der Einleitung", "Klang „Salamander Grand Piano V3“ von Alexander Holm, daraus gerendert\narchive.org/details/SalamanderGrandPianoV3\nLizenz CC BY 3.0: creativecommons.org/licenses/by/3.0"],
	["Jubel", "„Strong cheering - I“ aus „Free Crowd Cheering Sounds“ von Gregor Quendel (www.gregorquendel.com), gekürzt\nopengameart.org/content/free-crowd-cheering-sounds\nLizenz CC BY 4.0: creativecommons.org/licenses/by/4.0"],
	["Quietschende Reifen", "„Car tire squeal skid loop“ von Tom Haigh (audible-edge), Schleife von qubodup, Pegel angepasst\nopengameart.org/content/car-tire-squeal-skid-loop\nLizenz CC BY 3.0: creativecommons.org/licenses/by/3.0"],
]


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	PartyTheme.make_glass(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(PartyTheme.behind(dim, self))
	var panel := PanelContainer.new()
	PartyTheme.window(panel)
	add_child(panel)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	panel.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	margin.add_child(box)
	var title := Label.new()
	title.text = "Credits"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	PartyTheme.make_title(title, 32)
	box.add_child(title)
	for entry: Array in ENTRIES:
		var head := Label.new()
		head.text = entry[0]
		head.add_theme_font_size_override("font_size", 19)
		head.modulate = Color(0.8, 0.85, 1.0)
		box.add_child(head)
		var text := Label.new()
		text.text = entry[1]
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.custom_minimum_size = Vector2(800, 0)
		text.add_theme_font_size_override("font_size", 14)
		box.add_child(text)
	var close := Button.new()
	close.text = "Fertig"
	close.pressed.connect(_close)
	box.add_child(close)
	close.grab_focus.call_deferred()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()


func _close() -> void:
	closed.emit()
	queue_free()
