class_name GameVersion
extends RefCounted
## Version des Spiels aus project.godot (application/config/version).
## Im Repo steht "X.Y.Z-dev"; der Release-Build auf main trägt die echte Nummer ein
## (tools/release.sh). Nur Server und Clients mit gleicher Version spielen zusammen.


static func current() -> String:
	return str(ProjectSettings.get_setting("application/config/version", "unbekannt"))


## Experimenteller Build von dev (Export-Presets „… Experimental“, Feature-Tag "experimental"):
## Debug-Export mit Entwicklerwerkzeugen, eigene Version und eigener Datenordner.
static func is_experimental() -> bool:
	return OS.has_feature("experimental")
