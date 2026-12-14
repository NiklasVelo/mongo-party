extends Node
## Ein Spieler im Netztest der Flugzeuge, gestartet von tools/flieger_abgleich_lauf.sh:
##   --server                 nur der Server
##   --plane A --other B      Client, der Flugzeug A fliegt und beim Mitspieler Flugzeug B erwartet
## Endet bei Clients mit 0 (alles gut) oder 1.

const NetzSelbstlauf := preload("res://tools/netz_selbstlauf.gd")
const CmdLine := preload("res://core/cmdline.gd")
const Biplane := preload("res://minigames/flieger/biplane.gd")
const UNKNOWN := "flieger_gibtsnicht"

var _failed := 0


func _ready() -> void:
	if NetzSelbstlauf.run_if_direct(get_tree(), "tools/flieger_abgleich_lauf.sh"):
		set_process(false)
		return
	var port := CmdLine.get_value("port", "7992").to_int()
	get_tree().create_timer(25.0).timeout.connect(func() -> void: get_tree().quit(0 if CmdLine.has_flag("server") else 1))
	if CmdLine.has_flag("server"):
		NetworkManager.start_dedicated_server(port)
		return
	NetworkManager.join_game(CmdLine.get_value("name", "Test"), "127.0.0.1", port)
	var me := CmdLine.get_value("plane")
	var expected := CmdLine.get_value("other")
	await _wait_for("zwei Spieler", func() -> bool: return NetworkManager.has_joined() and NetworkManager.players.size() == 2)
	await get_tree().create_timer(1.0).timeout
	NetworkManager.request_set_cosmetics({ "hair": "partyhut", "plane": me })
	var my_id := NetworkManager.local_id()
	var other: int = NetworkManager.players.keys().filter(func(id: int) -> bool: return id != my_id)[0]
	# Nur das Flugzeug prüfen: Der schnellere Client ist schon bei der nächsten Stufe und hat dem
	# anderen sein Auto dazugegeben, der ganze Eintrag wäre dann nie gleich { Hut, Flugzeug }.
	await _wait_for("Flugzeug des anderen kommt an", func() -> bool:
		return NetworkManager.get_player_cosmetics(other).get("plane") == expected \
				and NetworkManager.get_player_cosmetics(my_id).get("plane") == me)
	var planes := {}
	for id: int in [my_id, other]:
		planes[id] = Biplane.new()
		add_child(planes[id])
		planes[id].build(id, NetworkManager.get_player_color(id))
	_check(planes[my_id].model == me, "eigenes Flugzeug im Luftkampf")
	_check(planes[other].model == expected, "Flugzeug des anderen im Luftkampf")
	# Mit Auto dazu: beides kommt an, das Flugzeug bleibt
	NetworkManager.request_set_cosmetics({ "hair": "partyhut", "plane": me, "kart": "auto_badewanne" })
	await _wait_for("Auto und Flugzeug zusammen", func() -> bool:
		return NetworkManager.get_player_cosmetics(other).get("kart") == "auto_badewanne" \
				and NetworkManager.get_player_cosmetics(my_id).get("kart") == "auto_badewanne")
	_check(planes[other].model == expected and planes[my_id].model == me, "Auto ändert das Flugzeug")
	await get_tree().create_timer(2.0).timeout
	# Der Server lässt eine unbekannte Kennung nicht durch, der Hut bleibt
	NetworkManager.request_set_cosmetics({ "hair": "partyhut", "plane": UNKNOWN })
	await _wait_for("unbekanntes Flugzeug fällt weg", func() -> bool:
		return NetworkManager.get_player_cosmetics(other) == { "hair": "partyhut" } \
				and NetworkManager.get_player_cosmetics(my_id) == { "hair": "partyhut" })
	_check(planes[my_id].model == "" and planes[other].model == "", "Doppeldecker statt des unbekannten Flugzeugs")
	# Auch wenn doch einmal eines ankommt (Server mit neueren Dateien)
	NetworkManager.players[other]["cosmetics"] = { "plane": UNKNOWN }
	NetworkManager.players_changed.emit()
	_check(planes[other].model == "", "Client fällt selbst auf den Doppeldecker zurück")
	await get_tree().create_timer(1.0).timeout
	print("ABGLEICH %s" % ("ok" if _failed == 0 else "FEHLER"))
	get_tree().quit(1 if _failed > 0 else 0)


func _wait_for(what: String, ready: Callable) -> void:
	for i in 80:
		if ready.call():
			break
		await get_tree().create_timer(0.1).timeout
	_check(ready.call(), what)


func _check(ok: bool, what: String) -> void:
	print("%s %s" % ["ok     " if ok else "FEHLER ", what])
	if not ok:
		_failed += 1
