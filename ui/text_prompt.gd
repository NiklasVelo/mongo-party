extends "res://ui/server_window.gd"
## Kleines Fenster für genau eine Eingabe (Passwort, Einladungscode, Servername), mit Bildschirmtastatur für den Controller.

const PadKeyboard := preload("res://ui/pad_keyboard.gd")
const CODE_LENGTH := 10

var edit: LineEdit
var _title := ""
var _hint := ""
var _start := ""
var _limit := 0
var _secret := false
var _code := false
var _done: Callable


## done(text) kommt, nachdem das Fenster zu ist; bei „Zurück“ gar nicht.
static func make(title: String, hint_text: String, limit: int, done: Callable, start := "", secret := false) -> Control:
	var prompt: Control = load("res://ui/text_prompt.gd").new()
	prompt._title = title
	prompt._hint = hint_text
	prompt._limit = limit
	prompt._done = done
	prompt._start = start
	prompt._secret = secret
	return prompt


## Womit sich eine Ablehnung beheben lässt (Account.DOOR_ERRORS): done({ password }) oder done({ invite }).
static func door(error: String, done: Callable) -> Control:
	if error == "invite_required":
		return code("Auf diesen Server kommst du nur mit einem Einladungscode.",
				func(text: String) -> void: done.call({ "invite": text }))
	var wrong := error == "server_password_wrong"
	return make("Server-Passwort", "Das Server-Passwort stimmt nicht." if wrong else "Dieser Server hat ein Passwort.", 64,
			func(text: String) -> void: done.call({ "password": text }), "", true)


static func code(hint_text: String, done: Callable) -> Control:
	var prompt := make("Einladungscode", hint_text, CODE_LENGTH + 1, done)
	prompt._code = true
	return prompt


func _ready() -> void:
	build(_title, 540)
	var text := hint(_hint)
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(text)
	edit = LineEdit.new()
	Loc.raw(edit)
	edit.max_length = _limit
	edit.secret = _secret
	edit.text = _start
	edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	edit.add_theme_font_size_override("font_size", 24)
	if _code:
		edit.placeholder_text = "XXXXX-XXXXX" # noloc
		edit.max_length = 0 # Kopiertes darf Leerzeichen haben, format_code kürzt
		edit.text_changed.connect(_on_code_typed)
	edit.text_submitted.connect(func(_t: String) -> void: _submit())
	box.add_child(edit)
	var keyboard := PadKeyboard.new()
	keyboard.setup(edit, _code)
	box.add_child(keyboard)
	var ok := make_button("OK", _submit, true) # noloc
	box.add_child(ok)
	add_footer()
	edit.grab_focus.call_deferred()


func _on_code_typed(text: String) -> void:
	var before := _clean(text.left(edit.caret_column)).length()
	edit.text = format_code(text)
	edit.caret_column = before + (1 if before > CODE_LENGTH / 2 else 0)


## "k7mq4 xptbc" -> "K7MQ4-XPTBC". Verwechseltes (8 statt B …) erkennt der Dienst.
static func format_code(text: String) -> String:
	var clean := _clean(text)
	var half := CODE_LENGTH / 2
	return clean.left(half) + "-" + clean.substr(half) if clean.length() > half else clean


static func _clean(text: String) -> String:
	return RegEx.create_from_string("[^A-Z0-9]").sub(text.to_upper(), "", true).left(CODE_LENGTH)


func _submit() -> void:
	if _code and _clean(edit.text).length() < CODE_LENGTH:
		say("Der Code hat 10 Zeichen, zum Beispiel K7MQ4-XPTBC.", true)
		return
	var text := edit.text
	if not _secret:
		text = text.strip_edges()
	if text == "":
		say("Bitte etwas eingeben.", true)
		return
	on_back()
	_done.call(text)
