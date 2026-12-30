class_name Settings
extends RefCounted
## Spielereinstellungen, gespeichert in user://settings.cfg (gleiche Datei wie Name/IP):
## Sprache, Eingabegerät, Grafik (Vollbild, VSync, Qualität), Lautstärke und Mausempfindlichkeit getrennt nach Art
## des Minispiels (Faktor, 1.0 = Standard). main.gd ruft beim Start apply_all() auf.

const CmdLine := preload("res://core/cmdline.gd")
const PATH := "user://settings.cfg"
## Tests nehmen eine andere Datei.
static var path := PATH

## Arten -> Anzeigename im Einstellungsfenster
const MOUSE_KINDS := { # loc
	"third_person": "Lauf-Spiele (Third-Person)",
	"first_person": "Ego-Sicht (Scharfschützen)",
	"flight": "Flugspiel",
	"kart": "Autospiel (Umschauen)",
}
const MIN_FACTOR := 0.2
const MAX_FACTOR := 3.0

## Grafikqualität: 0 niedrig (ohne SSAO und Leuchten, 75 % 3D-Auflösung), 1 mittel (ohne
## SSAO), 2 hoch (alles an)
const QUALITY_NAMES: Array[String] = ["Niedrig", "Mittel", "Hoch"] # loc

## Womit gespielt wird (Einstellung „Steuerung“, angewendet in ui/menu_pad.gd). Kennung -> Anzeigename.
## AUTO: das zuletzt benutzte Gerät. KEYBOARD: Controller werden ganz ignoriert. CONTROLLER: der Controller, wo
## er unterstützt wird; Maus und Tastatur gehen trotzdem weiter, damit sich niemand aussperrt.
const INPUT_AUTO := "auto"
const INPUT_KEYBOARD := "keyboard"
const INPUT_CONTROLLER := "controller"
const INPUT_DEVICES := { # loc
	"auto": "Automatisch",
	"keyboard": "Maus und Tastatur",
	"controller": "Controller",
}
static var input_device := INPUT_AUTO

## Eigene Sprache (Kennung, siehe Languages), "" = noch nie gewählt: dann gilt die des Systems.
static var language := ""
static var fullscreen := false
static var vsync := true
static var quality := 2
static var volume := 1.0 # Gesamtlautstärke 0..1
static var music_volume := 1.0
static var sfx_volume := 1.0
## So viel später (ms) kommt der Ton an, als das System meldet, z. B. bei Funkkopfhörern.
## Für Rhythmus-Spiele (Klavier-Hero).
const MIN_AUDIO_DELAY := -200
const MAX_AUDIO_DELAY := 500
static var audio_delay_ms := 0
## Beim Hosten den Port per UPnP im Router freigeben (core/port_forward.gd)
static var upnp := false

static var _mouse: Dictionary = {}
static var _loaded := false


## Alles anwenden (beim Start und nach Änderungen im Einstellungsfenster).
static func apply_all(tree: SceneTree) -> void:
	_ensure_loaded()
	if DisplayServer.get_name() == "headless":
		return
	var mode := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.window_get_mode() != mode:
		DisplayServer.window_set_mode(mode)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
	_apply_volume(&"Master", volume)
	_apply_volume(&"Musik", music_volume)
	_apply_volume(&"Effekte", sfx_volume)
	tree.root.scaling_3d_scale = 0.75 if quality == 0 else 1.0
	for node in tree.root.find_children("*", "WorldEnvironment", true, false):
		var env: Environment = (node as WorldEnvironment).environment
		if env and env.has_meta("styled"):
			apply_quality(env)


## Sprache beim Start: --lang, sonst die gewählte, sonst die der Plattform bzw. des Systems (Languages.choose_start).
static func start_language() -> String:
	_ensure_loaded()
	return Languages.choose_start(CmdLine.get_value("lang"), language, Platform.language())


static func _apply_volume(bus: StringName, value: float) -> void:
	var index := AudioServer.get_bus_index(bus)
	if index < 0:
		return
	AudioServer.set_bus_volume_db(index, linear_to_db(maxf(value, 0.0001)))
	AudioServer.set_bus_mute(index, value <= 0.001)


## Qualitätsabhängige Effekte eines Environments setzen (auch aus VisualStyle).
static func apply_quality(env: Environment) -> void:
	_ensure_loaded()
	env.ssao_enabled = quality >= 2
	env.glow_enabled = quality >= 1


## Faktor für eine Art, z. B. Settings.mouse("flight")
static func mouse(kind: String) -> float:
	_ensure_loaded()
	return float(_mouse.get(kind, 1.0))


static func set_mouse(kind: String, factor: float) -> void:
	_ensure_loaded()
	_mouse[kind] = _mouse_factor(factor)


## Kaputte Werte (kein Zahlenwert, nan) zählen als Standard: Mit nan stünde der Blick für immer still.
static func _mouse_factor(value: Variant) -> float:
	if not (value is float or value is int) or not is_finite(value):
		return 1.0
	return clampf(value, MIN_FACTOR, MAX_FACTOR)


static func upnp_wanted() -> bool:
	_ensure_loaded()
	return upnp


static func set_upnp(on: bool) -> void:
	_ensure_loaded()
	upnp = on
	save()


## Speichert die Mauswerte; andere Abschnitte der Datei bleiben erhalten.
static func save() -> void:
	var cfg := ConfigFile.new()
	cfg.load(path)
	for kind: String in _mouse:
		cfg.set_value("mouse", kind, _mouse[kind])
	if language != "":
		cfg.set_value("general", "language", language)
	cfg.set_value("input", "device", input_device)
	cfg.set_value("graphics", "fullscreen", fullscreen)
	cfg.set_value("graphics", "vsync", vsync)
	cfg.set_value("graphics", "quality", quality)
	cfg.set_value("audio", "volume", volume)
	cfg.set_value("audio", "music", music_volume)
	cfg.set_value("audio", "sfx", sfx_volume)
	cfg.set_value("audio", "delay_ms", audio_delay_ms)
	cfg.set_value("network", "upnp", upnp)
	cfg.save(path)


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return
	for kind: String in MOUSE_KINDS:
		_mouse[kind] = _mouse_factor(cfg.get_value("mouse", kind, 1.0))
	language = str(cfg.get_value("general", "language", ""))
	var device := str(cfg.get_value("input", "device", INPUT_AUTO))
	input_device = device if INPUT_DEVICES.has(device) else INPUT_AUTO
	fullscreen = bool(cfg.get_value("graphics", "fullscreen", false))
	upnp = cfg.get_value("network", "upnp", false) == true
	vsync = bool(cfg.get_value("graphics", "vsync", true))
	quality = clampi(int(cfg.get_value("graphics", "quality", 2)), 0, 2)
	volume = clampf(float(cfg.get_value("audio", "volume", 1.0)), 0.0, 1.0)
	music_volume = clampf(float(cfg.get_value("audio", "music", 1.0)), 0.0, 1.0)
	sfx_volume = clampf(float(cfg.get_value("audio", "sfx", 1.0)), 0.0, 1.0)
	audio_delay_ms = clampi(int(cfg.get_value("audio", "delay_ms", 0)), MIN_AUDIO_DELAY, MAX_AUDIO_DELAY)
