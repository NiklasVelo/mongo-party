extends SceneTree
## Schreibt die Datei „Credits und Lizenzen“, die neben dem Spiel liegt (Inhalt: core/credits.gd):
##   godot --headless --path . --script res://tools/credits_schreiben.gd -- ORDNER
## tools/release.sh und tools/experimental_build.sh rufen das auf. Mit genau dem Godot starten, das auch
## exportiert: Die Lizenzen der Engine kommen aus ihm selbst.

const Credits := preload("res://core/credits.gd")


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		printerr("Aufruf: … --script res://tools/credits_schreiben.gd -- ORDNER")
		quit(1)
		return
	var path := args[0].path_join(Credits.FILE_NAME)
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null or not file.store_string(Credits.file_text()):
		printerr("Kann %s nicht schreiben" % path)
		quit(1)
		return
	file.close()
	print(path)
	quit()
