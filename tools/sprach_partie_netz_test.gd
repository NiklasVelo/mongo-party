extends Node
## Ein Client in der ganzen Partie mit allen Sprachspielen, gestartet von tools/sprach_partie_lauf.sh: das normale
## Spiel (core/main.tscn) mit seinen Argumenten, dazu schreibt dieser Knoten jeden Text mit, der sichtbar in einem
## Label, Knopf, Eingabefeld oder Schild steht:
##   --texte DATEI   je Zeile Phase, Minispiel und Text (JSON), jeder Text je Minispiel und Phase nur einmal
## Selbst gezeichnete Texte (draw_string) sieht er nicht.

const CmdLine := preload("res://core/cmdline.gd")
const INTERVAL := 0.1

var _file: FileAccess
var _seen := {}
var _wait := 0.0


func _ready() -> void:
	if get_tree().current_scene == self: # über den Wechsel ins Spiel hinweg behalten
		var spy := Node.new()
		spy.set_script(get_script())
		get_tree().root.add_child.call_deferred(spy)
		get_tree().change_scene_to_file.call_deferred("res://core/main.tscn")
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	_file = FileAccess.open(CmdLine.get_value("texte"), FileAccess.WRITE)


func _process(delta: float) -> void:
	_wait -= delta
	if _file == null or _wait > 0.0:
		return
	_wait = INTERVAL
	_collect(get_tree().root)


func _collect(node: Node) -> void:
	if (node is CanvasItem or node is Node3D) and not node.visible:
		return
	if node is RichTextLabel:
		_note(node.get_parsed_text()) # schon übersetzt, ohne Auszeichnungen
	elif node is Label or node is Label3D or node is Button:
		_note(node.atr(node.text))
	elif node is LineEdit:
		_note(node.text)
		_note(node.atr(node.placeholder_text))
	if node is Control:
		_note(node.atr(node.tooltip_text))
	for child in node.get_children():
		_collect(child)


func _note(text: String) -> void:
	if text.strip_edges() == "":
		return
	var row: Array = [GameManager.Phase.keys()[GameManager.phase], GameManager.minigame_id, text]
	if not _seen.has(row):
		_seen[row] = true
		_file.store_line(JSON.stringify(row))
		_file.flush()
