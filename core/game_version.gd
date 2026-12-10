class_name GameVersion
extends RefCounted
## Version des Spiels aus project.godot (application/config/version).
## Im Repo steht "X.Y.Z-dev"; der Release-Build auf main trägt die echte Nummer ein
## (tools/release.sh). Nur Server und Clients mit gleicher Version spielen zusammen.


static func current() -> String:
	return str(ProjectSettings.get_setting("application/config/version", "unbekannt"))
