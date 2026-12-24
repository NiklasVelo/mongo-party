extends Node
## Ein Rechner im Netztest der Servernachrichten, gestartet von tools/sprachen_lauf.sh:
##   --server             nur der Server; schickt zwei Clients dieselben Nachrichten
##   --name N --lang L    Client; muss sie in seiner Sprache sehen
## Endet bei Clients mit 0 (alles gut) oder 1.

const CmdLine := preload("res://core/cmdline.gd")
## So heißt ein Spieler und zugleich ein Team: Der Spieler darf nie „Team Turquoise“ heißen.
const TRICKY := "Team Türkis"
const WANTED := {
	"de": ["Team Türkis & Ben gewinnen!", "Team Türkis gewinnt!", "Der Server ist voll (max. 12 Spieler)."],
	"en": ["Team Türkis & Ben win!", "Team Turquoise wins!", "The server is full (max. 12 players)."],
}

var _failed := 0
var _reason := ""


func _ready() -> void:
	var port := CmdLine.get_value("port", "7991").to_int()
	get_tree().create_timer(25.0).timeout.connect(func() -> void: get_tree().quit(1))
	if CmdLine.has_flag("server"):
		await _serve(port)
		return
	var language := CmdLine.get_value("lang")
	Languages.apply(language)
	NetworkManager.disconnected.connect(func(reason: String) -> void: _reason = reason)
	NetworkManager.join_game(CmdLine.get_value("name"), "127.0.0.1", port)
	await _wait_for(func() -> bool: return not GameManager.awards.is_empty())
	var award: Dictionary = GameManager.awards[0] if not GameManager.awards.is_empty() else { "title": "", "text": "" }
	_equal(Loc.render(award["title"]), WANTED[language][0], "Namen und Mehrzahl")
	_equal(Loc.render(award["text"]), WANTED[language][1], "Teamname")
	await _wait_for(func() -> bool: return _reason != "")
	_equal(_reason, WANTED[language][2], "Ablehnung beim Beitreten")
	print("SPRACHEN %s %s" % [language, "ok" if _failed == 0 else "FEHLER"])
	get_tree().quit(1 if _failed > 0 else 0)


func _serve(port: int) -> void:
	NetworkManager.start_dedicated_server(port)
	await _wait_for(func() -> bool: return NetworkManager.players.size() == 2)
	var names: Array = NetworkManager.players.values().map(func(p: Dictionary) -> String: return p["name"])
	names.sort_custom(func(a: String, _b: String) -> bool: return a == TRICKY)
	GameManager.awards = [{ "title": Minigame.winner_message(names), "text": Minigame.winner_message([Loc.msg(TRICKY)]) }]
	GameManager._broadcast_state()
	await get_tree().create_timer(1.0).timeout
	for id: int in NetworkManager.players.keys():
		NetworkManager._kick(id, Loc.msg_n("Der Server ist voll (max. %d Spieler).", "Der Server ist voll (max. %d Spieler).", 12))


func _wait_for(ready: Callable) -> void:
	for i in 200:
		if ready.call():
			return
		await get_tree().create_timer(0.1).timeout


func _equal(value: String, wanted: String, what: String) -> void:
	print("%s  %s: %s" % ["ok" if value == wanted else "FEHLER", what, value])
	_failed += int(value != wanted)
