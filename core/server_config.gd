class_name ServerConfig
extends RefCounted
## Einstellungsdatei eines selbst betriebenen Servers (--server-config DATEI, docs/server-hosten.md). Vorlage und
## Startskripte liegen in server_paket/. Je Zeile „name = wert“, Zeilen mit # sind Kommentare.
##
## Fehler stehen als Servernachrichten (Loc.msg) in errors und nennen nur die Zeile, nie den Inhalt: Er könnte das Passwort sein.

const CmdLine := preload("res://core/cmdline.gd")
const KEYS: Array[String] = ["name", "access", "password", "guests", "port", "max_players", "key_file", "upnp", "language"]
const ACCESS: Array[String] = ["public", "password", "invite"]
const YES: Array[String] = ["on", "yes", "true", "1", "an", "ja"]
const NO: Array[String] = ["off", "no", "false", "0", "aus", "nein"]
const KEY_PREFIX := "mongo-server-" # wie AccountClient.HOSTED_PREFIX
const MIN_PLAYERS := 2 # wie hosting.MIN_PLAYERS im Konto-Dienst
const MAX_PLAYERS := 12 # wie NetworkManager.MAX_PLAYERS
const MIN_PORT := 1024 # darunter prüft der Konto-Dienst die Erreichbarkeit nicht, und Linux verlangt root
const MAX_SIZE := 64 * 1024
const BOM: PackedByteArray = [0xEF, 0xBB, 0xBF]

var title := ""
var access := "" # "" = wie im Spiel eingestellt
var password := ""
var guests: Variant = null # bool, null = wie im Spiel eingestellt
var port := 7777
var max_players := MAX_PLAYERS
var key_file := "" # voller Pfad
var key := ""
var upnp := false
var language := ""
var errors: Array[Dictionary] = []

static var _current: ServerConfig = null


## Die Einstellungen aus --server-config, ohne den Schalter lauter Standardwerte.
static func current() -> ServerConfig:
	if _current == null:
		_current = ServerConfig.new()
		if CmdLine.has_flag("server-config"):
			_current.read(CmdLine.get_value("server-config"))
	return _current


## Was der Konto-Dienst wissen muss (Account), leer = alles bleibt, wie es im Spiel eingestellt ist.
func service_settings() -> Dictionary:
	var result := {}
	if title != "":
		result["title"] = title
	if access != "":
		result["access"] = access
	if password != "":
		result["password"] = password
	if guests != null:
		result["guests"] = guests
	return result


func read(path: String) -> void:
	if path == "" or not FileAccess.file_exists(path):
		errors.append(Loc.msg("Die Einstellungsdatei fehlt: %s", [path]))
		return
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		errors.append(Loc.msg("Die Einstellungsdatei lässt sich nicht öffnen: %s", [path]))
		return
	if file.get_length() > MAX_SIZE: # abgeschnitten könnte gerade das Passwort fehlen
		errors.append(Loc.msg("Die Einstellungsdatei ist zu groß (höchstens %d KB).", [MAX_SIZE / 1024]))
		return
	var bytes := file.get_buffer(MAX_SIZE)
	# Der Windows-Editor kann auch UTF-16 speichern: Dazwischen stehen Nullbytes, das ergäbe lauter unbekannte Zeilen.
	# Beim alten „ANSI“ wären Umlaute in Name und Passwort still andere Zeichen.
	var text := bytes.get_string_from_utf8()
	if bytes.has(0) or text.to_utf8_buffer() != (bytes.slice(3) if bytes.slice(0, 3) == BOM else bytes):
		errors.append(Loc.msg("Bitte speichere die Einstellungsdatei als Text mit der Codierung UTF-8."))
		return
	parse(text, path.get_base_dir())


func parse(text: String, folder: String) -> void:
	var values := {}
	var lines := text.trim_prefix(char(0xFEFF)).replace("\r\n", "\n").replace("\r", "\n").split("\n")
	for i in lines.size():
		var line := lines[i].strip_edges()
		if line == "" or line.begins_with("#"):
			continue
		var at := line.find("=")
		if at < 0:
			errors.append(Loc.msg("Zeile %d: Hier fehlt das Gleichheitszeichen, z. B. port = 7777.", [i + 1]))
			continue
		var setting := line.left(at).strip_edges().to_lower()
		if not KEYS.has(setting):
			errors.append(Loc.msg("Zeile %d: Diese Einstellung gibt es nicht. Möglich sind: %s", [i + 1, ", ".join(KEYS)]))
		elif values.has(setting):
			errors.append(Loc.msg("Zeile %d: %s steht schon weiter oben in der Datei.", [i + 1, setting]))
		else:
			values[setting] = _unquote(line.substr(at + 1).strip_edges())
			if values[setting] != "": # leer = Standard
				_apply(setting, values[setting], i + 1, folder)
	_check_key()


static func _unquote(value: String) -> String:
	return value.substr(1, value.length() - 2) if value.length() >= 2 and value.begins_with("\"") and value.ends_with("\"") else value


func _apply(setting: String, value: String, line: int, folder: String) -> void:
	match setting:
		"name":
			if value.length() < 3 or value.length() > 32:
				errors.append(Loc.msg("Zeile %d: name muss 3 bis 32 Zeichen lang sein.", [line]))
			title = value
		"access":
			access = value.to_lower()
			if not ACCESS.has(access):
				errors.append(Loc.msg("Zeile %d: access muss public (öffentlich), password (mit Passwort) oder invite (nur mit Einladung) sein.", [line]))
		"password":
			if value.length() < 4 or value.length() > 64:
				errors.append(Loc.msg("Zeile %d: Das Passwort muss 4 bis 64 Zeichen lang sein.", [line]))
			password = value
		"guests":
			guests = _switch(setting, value, line)
		"upnp":
			upnp = _switch(setting, value, line)
		"port":
			port = _number(setting, value, line, MIN_PORT, 65535)
		"max_players":
			max_players = _number(setting, value, line, MIN_PLAYERS, MAX_PLAYERS)
		"key_file":
			key_file = value if value.is_absolute_path() else folder.path_join(value)
		"language":
			language = value.to_lower()
			if not Languages.choices().has(language):
				errors.append(Loc.msg("Zeile %d: Diese Sprache gibt es nicht. Möglich sind: %s", [line, ", ".join(Languages.choices())]))


func _switch(setting: String, value: String, line: int) -> bool:
	if not YES.has(value.to_lower()) and not NO.has(value.to_lower()):
		errors.append(Loc.msg("Zeile %d: %s muss on (an) oder off (aus) sein.", [line, setting]))
	return YES.has(value.to_lower())


func _number(setting: String, value: String, line: int, lowest: int, highest: int) -> int:
	var number := value.to_int() if value.is_valid_int() and value.length() < 9 else -1
	if number < lowest or number > highest:
		errors.append(Loc.msg("Zeile %d: %s muss eine Zahl von %d bis %d sein.", [line, setting, lowest, highest]))
	return number


## Name, Zugang, Passwort und Gäste merkt sich der Konto-Dienst zum Schlüssel. Ohne ihn wären sie wirkungslos, und wer ein
## Passwort einträgt, muss sich darauf verlassen können.
func _check_key() -> void:
	if password != "" and access != "password":
		errors.append(Loc.msg("Es steht ein Passwort in der Datei, aber nicht access = password. So käme jeder ohne Passwort herein."))
	if guests == true and access in ["password", "invite"]:
		errors.append(Loc.msg("Gäste (guests = on) gehen nur mit access = public."))
	if key_file == "":
		if title != "" or password != "" or guests != null or access in ["password", "invite"]:
			errors.append(Loc.msg("name, access, password und guests brauchen einen Schlüssel (key_file). Du bekommst ihn im Spiel unter „Mein Server“."))
		return
	if key_file.to_lower().contains(KEY_PREFIX): # der Schlüssel selbst statt der Datei: nicht als „Datei fehlt“ ins Log
		key_file = ""
		errors.append(Loc.msg("Bei key_file steht der Schlüssel selbst. Speichere ihn in eine eigene Datei, z. B. server-key.txt, und trag deren Namen ein."))
		return
	if not FileAccess.file_exists(key_file):
		errors.append(Loc.msg("Die Schlüsseldatei fehlt: %s", [key_file]))
		return
	key = FileAccess.get_file_as_string(key_file).trim_prefix(char(0xFEFF)).strip_edges()
	if not key.begins_with(KEY_PREFIX) or key.length() < 32 or key.length() > 100 or key.contains(" ") or key.contains("\n"):
		key = ""
		errors.append(Loc.msg("In der Schlüsseldatei steht kein Schlüssel aus „Mein Server“. Er beginnt mit mongo-server-, und sonst darf nichts in der Datei stehen."))


## Kurz, womit der Server startet, ohne Passwort und Schlüssel.
func summary() -> Array[Dictionary]:
	var result: Array[Dictionary] = [Loc.msg("Port %d (UDP), höchstens %d Spieler", [port, max_players])]
	if key == "":
		result.append(Loc.msg("Ohne Schlüssel: Der Server hat keinen Namen und steht in keiner Liste. Jeder, der die Adresse kennt, kann beitreten."))
	elif service_settings().is_empty():
		result.append(Loc.msg("Mit Schlüssel: Name und Zugang gelten, wie sie im Spiel eingestellt sind."))
	else:
		result.append(Loc.msg("Mit Schlüssel: Name und Zugang aus dieser Datei werden jetzt eingestellt."))
	return result
