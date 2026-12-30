extends "res://ui/server_window.gd"
## Server melden: ein Grund, mehr nicht. Ansehen und ausblenden können ihn nur wir (docs/serverliste.md).

signal reported(text: String, is_error: bool)

const REASONS := { # loc
	"name": "Beleidigender oder anstößiger Name",
	"behaviour": "Beleidigungen oder Belästigung auf dem Server",
	"cheating": "Schummeln oder veränderte Spielregeln",
	"other": "Etwas anderes",
}

var server_id := ""
var server_title := ""


func _ready() -> void:
	build("Server melden", 560)
	var shown := named(server_title, 20, PartyTheme.GOLD)
	shown.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(shown)
	box.add_child(hint("Was stimmt mit diesem Server nicht? Wir sehen uns die Meldung an und blenden ihn aus, wenn es nötig ist."))
	for reason: String in REASONS:
		box.add_child(make_button(REASONS[reason], _send.bind(reason)))
	add_footer()
	MenuPad.first(back)
	back.grab_focus.call_deferred()


func _send(reason: String) -> void:
	for button: Button in box.find_children("*", "Button", true, false):
		button.disabled = button != back
	var r: Dictionary = await Account.report_server(server_id, reason)
	if not is_inside_tree():
		return
	reported.emit("Danke, die Meldung ist angekommen." if r.ok else String(r.message), not r.ok)
	on_back()
