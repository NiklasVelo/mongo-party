extends SceneTree
## Zwischenschicht zur Plattform (core/platform/): Ohne Plattform antwortet das System wie bisher, eine Plattform
## überschreibt nur ihren Teil, und eine fehlende bricht nichts.
##   godot --headless --path . --script tools/plattform_test.gd

const Layer := preload("res://core/platform/platform.gd")
const Backend := preload("res://core/platform/platform_backend.gd")
## Außerhalb von core/platform/ fragt niemand das System direkt nach diesen Dingen.
const DIRECT: Array[String] = ["OS.get_locale(", "OS.get_name("]

var _failed := 0


class Fake extends PlatformBackend:
	func id() -> String:
		return "fake"

	func can_login() -> bool:
		return true

	func login_proof() -> String:
		await Engine.get_main_loop().process_frame
		return "nachweis"


func _init() -> void:
	_run()


func _run() -> void:
	await process_frame
	_check(Layer.BACKENDS.is_empty() and Layer.id() == "", "ohne Plattform: keine Kennung")
	_check(Layer.language() == OS.get_locale() and Layer.device_name() == OS.get_name(), "ohne Plattform: System gilt")
	_check(Layer.player_name() == "" and not Layer.can_login() and await Layer.login_proof() == "",
		"ohne Plattform: keine Anmeldung")
	var here := OS.get_name().to_lower()
	_check(Layer._choose({"gibtsnicht": "res://core/platform/platform_backend.gd"}).id() == "", "fremdes Merkmal")
	_check(Layer._choose({here: "res://core/platform/fehlt.gd"}).get_script() == Backend, "fehlende Datei bricht nichts")
	_check(Layer._choose({here: "res://core/platform/platform.gd"}).get_script() == Backend, "falsches Skript bricht nichts")
	Layer._backend = Fake.new()
	_check(Layer.id() == "fake" and Layer.can_login() and await Layer.login_proof() == "nachweis", "Plattform antwortet")
	_check(Layer.language() == OS.get_locale(), "Plattform erbt den Rest")
	Layer._backend = null
	for dir: String in ["res://core", "res://ui", "res://minigames"]:
		_check_direct(dir)
	print("Plattform: %d Fehler" % _failed)
	quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


func _check_direct(dir: String) -> void:
	if dir == "res://core/platform":
		return
	for sub in DirAccess.get_directories_at(dir):
		_check_direct(dir.path_join(sub))
	for file in DirAccess.get_files_at(dir):
		if file.get_extension() != "gd":
			continue
		var text := FileAccess.get_file_as_string(dir.path_join(file))
		for call in DIRECT:
			_check(not text.contains(call), "%s: %s statt Platform" % [dir.path_join(file), call])
