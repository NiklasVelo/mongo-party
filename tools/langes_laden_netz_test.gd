extends Node
## Ein Rechner für tools/langes_laden_lauf.sh: das normale Spiel, das mit --laden SEKUNDEN beim Laden des Minispiels so lange
## stillsteht wie ein langsamer Rechner auf einer großen Karte.

const NetzSelbstlauf := preload("res://tools/netz_selbstlauf.gd")
const CmdLine := preload("res://core/cmdline.gd")
const MainScene := preload("res://core/main.tscn")

var _stall := 0.0
var _step := 0


func _ready() -> void:
	set_process(false)
	if NetzSelbstlauf.run_if_direct(get_tree(), "tools/langes_laden_lauf.sh"):
		return
	_stall = CmdLine.get_value("laden", "0").to_float()
	# ENet trennt je nach gemessener Laufzeit nach 5 bis 30 s Schweigen. Damit der Test nicht vom Zufall abhängt: hier immer nach 5 s
	NetworkManager.usual_timeout_msec = 5000
	if CmdLine.has_flag("server"):
		NetworkManager.player_registered.connect(func(id: int) -> void: NetworkManager.set_patient(id, false))
		GameManager.state_changed.connect(_stall_server)
	else:
		set_process(_stall > 0.0)
	get_tree().root.add_child.call_deferred(MainScene.instantiate()) # der GameManager sucht /root/Main


func _process(_delta: float) -> void:
	var busy := GameManager._loading_path != ""
	if busy and _step == 0:
		print("STEHT %.0f s" % _stall)
		OS.delay_msec(roundi(_stall * 1000.0))
		_step = 1
	elif not busy and _step == 1: # geladen; die Meldung an den Server geht erst im nächsten Bild hinaus …
		_step = 2
	elif _step == 2: # … und das dauert auch lange: Solange fehlen dem Server die Bestätigungen
		set_process(false)
		OS.delay_msec(7000)
		print("WEITER")


## Der Server hängt beim Laden auch, noch im selben Bild, in dem er das Intro ansagt.
func _stall_server() -> void:
	if GameManager.phase == GameManager.Phase.INTRO and _step == 0:
		_step = 1
		print("SERVER STEHT %.0f s" % _stall)
		OS.delay_msec(roundi(_stall * 1000.0))
