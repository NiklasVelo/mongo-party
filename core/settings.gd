class_name Settings
extends RefCounted
## Spielereinstellungen, gespeichert in user://settings.cfg (gleiche Datei wie Name/IP).
## Mausempfindlichkeit getrennt nach Art des Minispiels, jeweils als Faktor (1.0 = Standard).

const PATH := "user://settings.cfg"

## Arten -> Anzeigename im Einstellungsfenster
const MOUSE_KINDS := {
	"third_person": "Lauf-Spiele (Third-Person)",
	"first_person": "Ego-Sicht (Scharfschützen)",
	"flight": "Flugspiel",
	"kart": "Autospiel (Umschauen)",
}
const MIN_FACTOR := 0.2
const MAX_FACTOR := 3.0

static var _mouse: Dictionary = {}
static var _loaded := false


## Faktor für eine Art, z. B. Settings.mouse("flight")
static func mouse(kind: String) -> float:
	_ensure_loaded()
	return float(_mouse.get(kind, 1.0))


static func set_mouse(kind: String, factor: float) -> void:
	_ensure_loaded()
	_mouse[kind] = clampf(factor, MIN_FACTOR, MAX_FACTOR)


## Speichert die Mauswerte; andere Abschnitte der Datei bleiben erhalten.
static func save() -> void:
	var cfg := ConfigFile.new()
	cfg.load(PATH)
	for kind: String in _mouse:
		cfg.set_value("mouse", kind, _mouse[kind])
	cfg.save(PATH)


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	for kind: String in MOUSE_KINDS:
		_mouse[kind] = clampf(float(cfg.get_value("mouse", kind, 1.0)), MIN_FACTOR, MAX_FACTOR)
