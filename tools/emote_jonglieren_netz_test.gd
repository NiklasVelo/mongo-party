extends Node
## Ein Rechner im Netztest „Jonglieren“, gestartet von tools/emote_jonglieren_lauf.sh: sitzt in der Lobby
## und schreibt jede Änderung auf, wer jongliert und wie viele Bälle an dessen Figur hängen
## („STAND Name Bälle Zeit“). Bot1 fängt an, sobald zwei da sind, und bricht ab, wenn der dritte 3 s da ist.

const NetzSelbstlauf := preload("res://tools/netz_selbstlauf.gd")
const MainScene := preload("res://core/main.tscn")
const CmdLine := preload("res://core/cmdline.gd")
const ID := "jonglieren"

var _figures: Dictionary = {} # Spieler -> Figur
var _shown: Dictionary = {} # Name -> Bälle
var _step := 0
var _wait := 0.0


func _ready() -> void:
	if NetzSelbstlauf.run_if_direct(get_tree(), "tools/emote_jonglieren_lauf.sh"):
		set_process(false)
		return
	get_tree().root.add_child.call_deferred(MainScene.instantiate())


func _process(delta: float) -> void:
	var ids := NetworkManager.get_sorted_ids()
	for id in ids:
		if not _figures.has(id):
			var figure: Character = preload("res://core/character/character.tscn").instantiate()
			add_child(figure)
			figure.setup_for_player(id)
			_figures[id] = figure
		var player := NetworkManager.get_player_name(id)
		var count: int = _figures[id].find_children("Jonglierbaelle*", "", true, false).reduce(
				func(sum: int, root: Node) -> int: return sum + root.get_child_count(), 0)
		if _shown.get(player, 0) != count:
			_shown[player] = count
			print("STAND %s %d %.2f" % [player, count, Time.get_unix_time_from_system()])
	if CmdLine.get_value("name") != "Bot1" or not NetworkManager.has_joined():
		return
	if (_step == 0 and ids.size() >= 2) or (_step == 1 and ids.size() >= 3):
		_wait += delta
	if _wait > (1.0 if _step == 0 else 3.0):
		_step += 1
		_wait = 0.0
		NetworkManager.request_emote(ID) # beim zweiten Mal: Abbruch
