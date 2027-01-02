extends Node
## Ein Rechner für tools/langes_laden_lauf.sh: das normale Spiel, das mit --laden SEKUNDEN beim Laden des Minispiels so lange
## stillsteht wie ein langsamer Rechner auf einer großen Karte.

const NetzSelbstlauf := preload("res://tools/netz_selbstlauf.gd")
const CmdLine := preload("res://core/cmdline.gd")
const MainScene := preload("res://core/main.tscn")

var _stall := 0.0


func _ready() -> void:
	set_process(false)
	if NetzSelbstlauf.run_if_direct(get_tree(), "tools/langes_laden_lauf.sh"):
		return
	_stall = CmdLine.get_value("laden", "0").to_float()
	set_process(_stall > 0.0)
	if CmdLine.has_flag("server"):
		NetworkManager.player_registered.connect(_be_strict)
	get_tree().root.add_child.call_deferred(MainScene.instantiate()) # der GameManager sucht /root/Main


func _process(_delta: float) -> void:
	if GameManager._loading_path == "": # noch nicht am Laden
		return
	set_process(false)
	print("STEHT %.0f s" % _stall)
	OS.delay_msec(roundi(_stall * 1000.0))
	print("WEITER")


## ENet trennt je nach gemessener Laufzeit nach 5 bis 30 s Schweigen. Damit der Test nicht vom Zufall abhängt: hier immer nach 5 s.
func _be_strict(id: int) -> void:
	(multiplayer.multiplayer_peer as ENetMultiplayerPeer).get_peer(id).set_timeout(0, 5000, 5000)
