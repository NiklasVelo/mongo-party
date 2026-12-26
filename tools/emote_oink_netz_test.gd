extends Node
## Ein Rechner im Netztest „Oink“, gestartet von tools/emote_oink_lauf.sh: sitzt in der Lobby und schreibt jedes
## empfangene Oink auf, das die Figur des Spielers auch abspielt („OINK Name“). Sind zwei da, löst Bot1 es zweimal
## sofort hintereinander aus, am eigenen Rechner vorbei an der Abklingzeit: Der Server darf nur eines verteilen.

const NetzSelbstlauf := preload("res://tools/netz_selbstlauf.gd")
const MainScene := preload("res://core/main.tscn")
const CmdLine := preload("res://core/cmdline.gd")
const ID := "oink"

var _figures: Dictionary = {} # Spieler -> Figur
var _wait := 0.0


func _ready() -> void:
	if NetzSelbstlauf.run_if_direct(get_tree(), "tools/emote_oink_lauf.sh"):
		set_process(false)
		return
	NetworkManager.emote_played.connect(_on_emote, CONNECT_DEFERRED) # nach den Figuren
	get_tree().root.add_child.call_deferred(MainScene.instantiate())


func _on_emote(id: int, emote_id: String) -> void:
	var figure: Character = _figures.get(id)
	if emote_id == ID and figure and figure._emote and figure._emote.id == ID:
		print("OINK ", NetworkManager.get_player_name(id))


func _process(delta: float) -> void:
	var ids := NetworkManager.get_sorted_ids()
	for id in ids:
		if not _figures.has(id):
			var figure: Character = preload("res://core/character/character.tscn").instantiate()
			add_child(figure)
			figure.setup_for_player(id)
			_figures[id] = figure
	if CmdLine.get_value("name") != "Bot1" or not NetworkManager.has_joined() or ids.size() < 2 or _wait > 1.0:
		return
	_wait += delta
	if _wait > 1.0:
		for i in 2:
			NetworkManager._own_emote_time = -NetworkManager.EMOTE_COOLDOWN
			NetworkManager.request_emote(ID)
		print("GESENDET")
