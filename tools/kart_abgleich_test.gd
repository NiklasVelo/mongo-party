extends Node
## Ein Spieler im Netztest der Autos, gestartet von tools/kart_abgleich_lauf.sh:
##   --server             nur der Server
##   --car A --other B    Client, der Auto A fährt und beim Mitspieler Auto B erwartet
## Endet bei Clients mit 0 (alles gut) oder 1.

const NetzSelbstlauf := preload("res://tools/netz_selbstlauf.gd")
const CmdLine := preload("res://core/cmdline.gd")
const Kart := preload("res://minigames/kartrennen/kart.gd")
const UNKNOWN := "auto_gibtsnicht"

var _failed := 0


func _ready() -> void:
	if NetzSelbstlauf.run_if_direct(get_tree(), "tools/kart_abgleich_lauf.sh"):
		set_process(false)
		return
	var port := CmdLine.get_value("port", "7991").to_int()
	get_tree().create_timer(25.0).timeout.connect(func() -> void: get_tree().quit(0 if CmdLine.has_flag("server") else 1))
	if CmdLine.has_flag("server"):
		NetworkManager.start_dedicated_server(port)
		return
	NetworkManager.join_game(CmdLine.get_value("name", "Test"), "127.0.0.1", port)
	var me := CmdLine.get_value("car")
	await _wait_for("zwei Spieler", func() -> bool: return NetworkManager.has_joined() and NetworkManager.players.size() == 2)
	await get_tree().create_timer(1.0).timeout
	NetworkManager.request_set_cosmetics({ "hair": "partyhut", "kart": me })
	var my_id := NetworkManager.local_id()
	var other: int = NetworkManager.players.keys().filter(func(id: int) -> bool: return id != my_id)[0]
	await _wait_for("Auto des anderen kommt an", func() -> bool:
		return NetworkManager.get_player_cosmetics(other) == { "hair": "partyhut", "kart": CmdLine.get_value("other") } \
				and NetworkManager.get_player_cosmetics(my_id) == { "hair": "partyhut", "kart": me })
	var karts := {}
	for id: int in [my_id, other]:
		karts[id] = Kart.new()
		add_child(karts[id])
		karts[id].build(id, NetworkManager.get_player_color(id))
	_check(karts[my_id].car == me, "eigenes Auto im Rennen")
	_check(karts[other].car == CmdLine.get_value("other"), "Auto des anderen im Rennen")
	await get_tree().create_timer(2.0).timeout
	# Der Server lässt eine unbekannte Kennung nicht durch, der Hut bleibt
	NetworkManager.request_set_cosmetics({ "hair": "partyhut", "kart": UNKNOWN })
	await _wait_for("unbekanntes Auto fällt weg", func() -> bool:
		return NetworkManager.get_player_cosmetics(other) == { "hair": "partyhut" } \
				and NetworkManager.get_player_cosmetics(my_id) == { "hair": "partyhut" })
	_check(karts[my_id].car == "" and karts[other].car == "", "Standard-Kart statt des unbekannten Autos")
	# Auch wenn doch einmal eines ankommt (Server mit neueren Dateien)
	NetworkManager.players[other]["cosmetics"] = { "kart": UNKNOWN }
	NetworkManager.players_changed.emit()
	_check(karts[other].car == "", "Client fällt selbst auf das Standard-Kart zurück")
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
