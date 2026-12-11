extends Node
## Betrügerischer Client für tools/spieler_lauf.sh: versucht, sich mit fremder UID anzumelden.
##   godot --headless --path . res://tools/spieler_client.tscn -- --port N --trick TRICK --data DATEI
## TRICK: ehrlich (schreibt Schlüssel und Unterschrift nach DATEI), wiederholen (schickt sie noch
## einmal), falsch (fremder öffentlicher Schlüssel, mit eigenem unterschrieben), leer (ohne
## Unterschrift). Schreibt „ANGEMELDET“ oder „ABGEWIESEN“ ins Log.

const CmdLine := preload("res://core/cmdline.gd")
const PlayerIdentity := preload("res://core/player_identity.gd")


class FakeIdentity extends PlayerIdentity:
	var trick := ""
	var file := ""

	func sign_challenge(nonce: PackedByteArray) -> PackedByteArray:
		match trick:
			"wiederholen":
				return Marshalls.base64_to_raw(FileAccess.get_file_as_string(file + ".sig"))
			"leer":
				return PackedByteArray()
		var signature := super(nonce)
		if trick == "ehrlich":
			_write(".pem", public_key)
			_write(".sig", Marshalls.raw_to_base64(signature))
		return signature

	func _write(ending: String, text: String) -> void:
		var out := FileAccess.open(file + ending, FileAccess.WRITE)
		out.store_string(text)
		out.close()


func _ready() -> void:
	var identity := FakeIdentity.new()
	identity.trick = CmdLine.get_value("trick")
	identity.file = CmdLine.get_value("data")
	if identity.trick != "ehrlich":
		identity.public_key = FileAccess.get_file_as_string(identity.file + ".pem")
	NetworkManager._identity = identity
	NetworkManager.joined.connect(func() -> void: _end("ANGEMELDET"))
	NetworkManager.disconnected.connect(func(reason: String) -> void: _end("ABGEWIESEN: " + reason))
	NetworkManager.join_game("Trick", "127.0.0.1", CmdLine.get_value("port").to_int())


func _end(text: String) -> void:
	print(text)
	await get_tree().create_timer(0.5).timeout
	get_tree().quit()
