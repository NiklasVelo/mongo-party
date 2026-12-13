extends RefCounted
## Selbstlauf der Netztests: Die Szenen tools/*_netz_test.tscn, kart_abgleich_test.tscn,
## flieger_abgleich_test.tscn und
## royale_inventar_test.tscn sind nur ein Rechner (Server oder Client) ihres Lauf-Skripts. Startet man
## eine davon direkt (ohne Argumente nach „--“), führt sie stattdessen ihr Lauf-Skript aus, zeigt
## dessen Ausgabe und endet mit dessen Ergebnis (0 = alles gut). So ist jede *_test.tscn für sich
## ein vollständiger Test, statt ohne Server zu scheitern oder im Hauptmenü zu warten.
##   godot --headless --path . res://tools/kart_abgleich_test.tscn


## true, wenn die Szene direkt gestartet wurde; dann läuft das Lauf-Skript und die Szene endet danach.
static func run_if_direct(tree: SceneTree, script: String) -> bool:
	if not OS.get_cmdline_user_args().is_empty():
		return false
	var name := script.get_file().get_basename()
	var temp := OS.get_environment("TMPDIR") if OS.has_environment("TMPDIR") else OS.get_temp_dir()
	var out := temp.path_join("mongo_party_%s_%d" % [name, OS.get_process_id()])
	var project := ProjectSettings.globalize_path("res://")
	print("Selbstlauf: %s, Logs in %s" % [script, out])
	# Das Skript startet die Rechner mit derselben Godot-Datei wie dieser Test ($GODOT)
	var output := []
	var code := OS.execute("env", ["-C", project, "GODOT=" + OS.get_executable_path(), "bash", script, out],
			output, true)
	for text: String in output:
		print(text.strip_edges(false, true))
	print("SELBSTLAUF %s" % ("ok" if code == 0 else "FEHLER (Ergebnis %d)" % code))
	tree.quit(0 if code == 0 else 1)
	return true
