class_name Keybinds
extends RefCounted
## Tastenbelegung: welche Taste oder Maustaste zu welcher InputMap-Aktion gehört.
## Die Standardbelegung steht in project.godot ([input]); was der Spieler im Fenster
## „Tastenbelegung“ ändert, liegt in user://tastenbelegung.cfg und wird beim Start
## (main.gd) über die Standardbelegung gelegt.
##
## Jede Aktion hat bis zu SLOTS Belegungen (z. B. Ducken: Strg und C). Tasten werden als
## physische Taste gespeichert (gleiche Stelle auf jeder Tastatur, wie in project.godot).
##
## Texte mit Tastenhinweisen nutzen Platzhalter, z. B. Keybinds.fill("{jump} springen"),
## damit nach einer Änderung überall die richtige Taste steht.

## Speicherort (Tests lenken ihn um, damit die echte Belegung unberührt bleibt)
static var path := "user://tastenbelegung.cfg"
const SLOTS := 2

## Aktionen in der Reihenfolge des Fensters: Abschnitt, Aktion, Anzeigename
const ACTIONS: Array[Dictionary] = [ # loc
	{ "section": "Bewegung", "id": &"move_forward", "name": "Vorwärts" },
	{ "section": "Bewegung", "id": &"move_back", "name": "Rückwärts" },
	{ "section": "Bewegung", "id": &"move_left", "name": "Links" },
	{ "section": "Bewegung", "id": &"move_right", "name": "Rechts" },
	{ "section": "Bewegung", "id": &"jump", "name": "Springen" },
	{ "section": "Bewegung", "id": &"crouch", "name": "Ducken" },
	{ "section": "Bewegung", "id": &"dash", "name": "Sprinten / Dash" },
	{ "section": "Aktionen", "id": &"primary", "name": "Schießen / Aktion" },
	{ "section": "Aktionen", "id": &"aim", "name": "Zielen" },
	{ "section": "Aktionen", "id": &"interact", "name": "Benutzen" },
	{ "section": "Aktionen", "id": &"reload", "name": "Nachladen" },
	{ "section": "Aktionen", "id": &"drop", "name": "Ablegen" },
	{ "section": "Aktionen", "id": &"whistle", "name": "Pfeifen" },
	{ "section": "Aktionen", "id": &"melee", "name": "Messer (Mongo Royale)" },
	{ "section": "Aktionen", "id": &"map", "name": "Karte (Mongo Royale)" },
	{ "section": "Aktionen", "id": &"drum", "name": "Trommeln (Tung Sahur)" },
	{ "section": "Aktionen", "id": &"look_back", "name": "Nach hinten schauen" },
	{ "section": "Sonstiges", "id": &"emote_menu", "name": "Emote-Rad" },
	{ "section": "Sonstiges", "id": &"spectate_prev", "name": "Zuschauen: vorheriger" },
	{ "section": "Sonstiges", "id": &"spectate_next", "name": "Zuschauen: nächster" },
]

## Aktionen, die nur beim Zuschauen gelten: Sie dürfen sich Tasten mit dem Spiel teilen
## (Standard: E ist „Benutzen“ und „Zuschauen: nächster“), aber nicht untereinander.
const SPECTATE_ACTIONS: Array[StringName] = [&"spectate_prev", &"spectate_next"]

## Aktionen, die nie im selben Minispiel gelten und sich deshalb eine Taste teilen dürfen
## (Standard: F ist „Pfeifen“ im Verstecken und „Messer“ in Mongo Royale).
const NEVER_TOGETHER: Array[StringName] = [&"whistle", &"melee"]

## Fest vergebene Tasten, die sich nicht belegen lassen -> Grund
const RESERVED_KEYS := { # loc
	KEY_ESCAPE: "Menü",
	KEY_F11: "Vollbild",
	KEY_TAB: "Inventar",
	KEY_1: "Emotes", KEY_2: "Emotes", KEY_3: "Emotes", KEY_4: "Emotes",
	KEY_5: "Emotes", KEY_6: "Emotes", KEY_7: "Emotes", KEY_8: "Emotes",
}
const MOUSE_BUTTONS: Array[MouseButton] = [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE,
		MOUSE_BUTTON_XBUTTON1, MOUSE_BUTTON_XBUTTON2]

## Namen für Tasten, die Godot englisch benennt
const KEY_NAMES := { # loc
	KEY_SPACE: "Leertaste", KEY_SHIFT: "Shift", KEY_CTRL: "Strg", KEY_ALT: "Alt",
	KEY_META: "Win", KEY_ENTER: "Enter", KEY_KP_ENTER: "Enter (Ziffernblock)",
	KEY_BACKSPACE: "Rücktaste", KEY_DELETE: "Entf", KEY_INSERT: "Einfg", KEY_HOME: "Pos1",
	KEY_END: "Ende", KEY_PAGEUP: "Bild auf", KEY_PAGEDOWN: "Bild ab", KEY_CAPSLOCK: "Feststelltaste",
	KEY_UP: "Pfeil hoch", KEY_DOWN: "Pfeil runter", KEY_LEFT: "Pfeil links", KEY_RIGHT: "Pfeil rechts",
	KEY_ESCAPE: "Esc", KEY_TAB: "Tab", KEY_PAUSE: "Pause", KEY_PRINT: "Druck",
}
const MOUSE_NAMES := { # loc
	MOUSE_BUTTON_LEFT: "Linksklick", MOUSE_BUTTON_RIGHT: "Rechtsklick", MOUSE_BUTTON_MIDDLE: "Mausrad",
	MOUSE_BUTTON_XBUTTON1: "Maustaste 4", MOUSE_BUTTON_XBUTTON2: "Maustaste 5",
}

## Solange im Minispiel der Controller gilt (minigames/shared/pad_play.gd): Aktion -> Name des Knopfs. Dann nennen alle
## Hinweise den Knopf statt der Taste. Leer = Tastatur und Maus.
static var pad_names: Dictionary = {}

## Standardbelegung aus project.godot: Aktion -> Array[InputEvent] (SLOTS lang, null = frei)
static var _defaults: Dictionary = {}


## Gespeicherte Belegung laden und anwenden (beim Start aus main.gd).
static func load_saved() -> void:
	_ensure_defaults()
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return
	for entry: Dictionary in ACTIONS:
		var id: StringName = entry["id"]
		if not cfg.has_section_key("keys", id):
			continue
		var saved: Variant = cfg.get_value("keys", id)
		if not saved is Array:
			continue
		var events: Array = []
		for i in SLOTS:
			events.append(decode(str(saved[i])) if i < saved.size() else null)
		_set_events(id, events)


## Aktuelle Belegung speichern (nur Abweichungen vom Standard).
static func save() -> void:
	_ensure_defaults()
	var cfg := ConfigFile.new()
	for entry: Dictionary in ACTIONS:
		var id: StringName = entry["id"]
		var current := get_events(id)
		if _same_list(current, _defaults[id]):
			continue
		cfg.set_value("keys", id, current.map(func(e: InputEvent) -> String: return encode(e)))
	if not cfg.has_section("keys"):
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		return
	cfg.save(path)


## Alles auf die Standardbelegung zurück (noch nicht gespeichert).
static func reset_all() -> void:
	_ensure_defaults()
	for id: StringName in _defaults:
		_set_events(id, _defaults[id])


static func is_default() -> bool:
	_ensure_defaults()
	for id: StringName in _defaults:
		if not _same_list(get_events(id), _defaults[id]):
			return false
	return true


## Belegungen einer Aktion, immer SLOTS lang (null = frei).
static func get_events(action: StringName) -> Array:
	var events: Array = []
	if InputMap.has_action(action):
		for event in InputMap.action_get_events(action):
			if (event is InputEventKey or event is InputEventMouseButton) and events.size() < SLOTS:
				events.append(event)
	while events.size() < SLOTS:
		events.append(null)
	return events


## Belegt einen Platz einer Aktion neu. Hat eine andere Aktion die Taste schon, tauschen
## beide: die andere bekommt die bisherige Taste dieses Platzes (oder wird dort frei).
## Ergebnis: Liste der Anzeigenamen der Aktionen, die dabei etwas abgegeben haben.
static func assign(action: StringName, slot: int, event: InputEvent) -> Array[String]:
	_ensure_defaults()
	var changed: Array[String] = []
	var own := get_events(action)
	var old: InputEvent = own[slot]
	if event != null:
		event = normalized(event)
		# Gleiche Taste auf dem anderen Platz derselben Aktion: Plätze tauschen
		for i in SLOTS:
			if i != slot and same(own[i], event):
				own[i] = old
		for entry: Dictionary in ACTIONS:
			var other: StringName = entry["id"]
			if other == action or not conflicts(action, other):
				continue
			var events := get_events(other)
			for i in SLOTS:
				if same(events[i], event):
					events[i] = old if not _has(events, old) else null
					_set_events(other, events)
					changed.append(entry["name"])
	own[slot] = event
	_set_events(action, own)
	return changed


## Teilen sich die beiden Aktionen eine Taste, stört das? (Zuschauen gilt nur, wenn man
## nicht mehr mitspielt.)
static func conflicts(a: StringName, b: StringName) -> bool:
	if a in NEVER_TOGETHER and b in NEVER_TOGETHER:
		return false
	return (a in SPECTATE_ACTIONS) == (b in SPECTATE_ACTIONS)


## Aktionen, mit denen sich diese Aktion gerade eine Taste teilt (Anzeigenamen).
static func clashes(action: StringName) -> Array[String]:
	var result: Array[String] = []
	var own := get_events(action)
	for entry: Dictionary in ACTIONS:
		var other: StringName = entry["id"]
		if other == action or not conflicts(action, other):
			continue
		for event: InputEvent in get_events(other):
			if event != null and _has(own, event):
				result.append(entry["name"])
				break
	return result


## Warum sich diese Eingabe nicht belegen lässt ("" = geht).
static func refusal(event: InputEvent) -> String:
	if event is InputEventKey:
		var key := _physical(event)
		if RESERVED_KEYS.has(key):
			return Loc.t("%s ist fest vergeben (%s).") % [key_name(key), Loc.t(RESERVED_KEYS[key])]
		if key == KEY_NONE:
			return Loc.t("Diese Taste kennt das Spiel nicht.")
		return ""
	if event is InputEventMouseButton:
		return "" if event.button_index in MOUSE_BUTTONS else Loc.t("Das Mausrad lässt sich nicht belegen.")
	return Loc.t("Nur Tasten und Maustasten lassen sich belegen.")


## Nur Taste bzw. Maustaste, ohne Zusatztasten und Zustand.
static func normalized(event: InputEvent) -> InputEvent:
	if event is InputEventKey:
		var key := InputEventKey.new()
		key.physical_keycode = _physical(event)
		return key
	if event is InputEventMouseButton:
		var button := InputEventMouseButton.new()
		button.button_index = event.button_index
		return button
	return null


static func same(a: InputEvent, b: InputEvent) -> bool:
	if a == null or b == null:
		return a == b
	if a is InputEventKey and b is InputEventKey:
		return _physical(a) == _physical(b)
	if a is InputEventMouseButton and b is InputEventMouseButton:
		return a.button_index == b.button_index
	return false


# --- Texte -----------------------------------------------------------------------------------

## Name einer Belegung für Anzeigen, z. B. „Leertaste“, „Linksklick“, „E“ ("" = frei).
static func event_name(event: InputEvent) -> String:
	if event is InputEventKey:
		return key_name(_physical(event))
	if event is InputEventMouseButton:
		return Loc.t(MOUSE_NAMES[event.button_index]) if MOUSE_NAMES.has(event.button_index) \
				else Loc.t("Maustaste %d") % event.button_index
	return ""


## Name einer physischen Taste, so wie sie auf der Tastatur des Spielers beschriftet ist.
static func key_name(physical: Key) -> String:
	if KEY_NAMES.has(physical):
		return Loc.t(KEY_NAMES[physical])
	var shown := physical
	if DisplayServer.get_name() != "headless":
		var local := DisplayServer.keyboard_get_keycode_from_physical(physical)
		if local != KEY_NONE:
			shown = local
	if KEY_NAMES.has(shown):
		return Loc.t(KEY_NAMES[shown])
	var text := OS.get_keycode_string(shown)
	return text.to_upper() if text.length() == 1 else text


## Alle Belegungen einer Aktion für Hinweise, z. B. „Strg/C“; frei: „(nicht belegt)“.
static func label(action: StringName) -> String:
	if pad_names.has(action):
		return Loc.t(pad_names[action])
	var names: Array[String] = []
	for event: InputEvent in get_events(action):
		if event != null:
			names.append(event_name(event))
	return "/".join(names) if not names.is_empty() else Loc.t("(nicht belegt)")


## Womit man sich umschaut und zielt: „Maus“ oder der rechte Stick.
static func look_label() -> String:
	return Loc.t(pad_names.get(&"look", "Maus"))


## Laufen in einem Wort: „WASD“ (bei Einzelbuchstaben), sonst „W/A/S/D“.
static func move_label() -> String:
	if pad_names.has(&"move"):
		return Loc.t(pad_names[&"move"])
	var keys: Array[String] = []
	var compact := true
	for action: StringName in [&"move_forward", &"move_left", &"move_back", &"move_right"]:
		var text := first_label(action)
		keys.append(text)
		compact = compact and text.length() == 1
	return "".join(keys) if compact else "/".join(keys)


## Nur die erste Belegung einer Aktion, z. B. für „W Gas“.
static func first_label(action: StringName) -> String:
	if pad_names.has(action):
		return Loc.t(pad_names[action])
	for event: InputEvent in get_events(action):
		if event != null:
			return event_name(event)
	return Loc.t("(nicht belegt)")


## Ersetzt {aktion} durch deren Belegung, {move} durch „WASD“, {look} durch „Maus“ und {aktion.1} durch nur die
## erste Belegung. Beispiel: fill("{move} laufen · {jump} springen")
static func fill(text: String) -> String:
	if not text.contains("{"):
		return text
	if text.contains("{move}"):
		text = text.replace("{move}", move_label())
	if text.contains("{look}"):
		text = text.replace("{look}", look_label())
	if text.contains("{inventory}"): # keine Aktion: Tab ist fest
		text = text.replace("{inventory}", Loc.t(pad_names.get(&"inventory", "Tab")))
	for entry: Dictionary in ACTIONS:
		var id: String = entry["id"]
		if not text.contains("{" + id):
			continue # läuft in manchen HUDs jedes Bild
		text = text.replace("{%s.1}" % id, first_label(id))
		text = text.replace("{%s}" % id, label(id))
	return text


static func encode(event: InputEvent) -> String:
	if event is InputEventKey:
		return "key:%d" % _physical(event)
	if event is InputEventMouseButton:
		return "mouse:%d" % event.button_index
	return ""


static func decode(text: String) -> InputEvent:
	var parts := text.split(":")
	if parts.size() != 2 or not parts[1].is_valid_int():
		return null
	var event: InputEvent = null
	if parts[0] == "key":
		var key := InputEventKey.new()
		key.physical_keycode = parts[1].to_int() as Key
		event = key
	elif parts[0] == "mouse":
		var button := InputEventMouseButton.new()
		button.button_index = parts[1].to_int() as MouseButton
		event = button
	return event if event != null and refusal(event) == "" else null


# --- Intern ----------------------------------------------------------------------------------

static func _ensure_defaults() -> void:
	if not _defaults.is_empty():
		return
	for entry: Dictionary in ACTIONS:
		var id: StringName = entry["id"]
		if not InputMap.has_action(id):
			InputMap.add_action(id, 0.2)
		# Standard aus project.godot, nicht aus einer womöglich schon geänderten InputMap
		var events: Array = []
		var setting: Variant = ProjectSettings.get_setting("input/" + id)
		if setting is Dictionary:
			for event: Variant in setting.get("events", []):
				if (event is InputEventKey or event is InputEventMouseButton) and events.size() < SLOTS:
					events.append(normalized(event))
		while events.size() < SLOTS:
			events.append(null)
		_defaults[id] = events


## Ersetzt die Tasten und Maustasten einer Aktion; andere Eingaben (z. B. Gamepad) bleiben.
static func _set_events(action: StringName, events: Array) -> void:
	for event in InputMap.action_get_events(action):
		if event is InputEventKey or event is InputEventMouseButton:
			InputMap.action_erase_event(action, event)
	for event: InputEvent in events:
		if event != null:
			InputMap.action_add_event(action, normalized(event))


static func _has(events: Array, event: InputEvent) -> bool:
	if event == null:
		return false
	for other: InputEvent in events:
		if same(other, event):
			return true
	return false


static func _same_list(a: Array, b: Array) -> bool:
	for i in SLOTS:
		if not same(a[i], b[i]):
			return false
	return true


static func _physical(event: InputEventKey) -> Key:
	if event.physical_keycode != KEY_NONE:
		return event.physical_keycode
	return event.keycode # z. B. von Bildschirmtastaturen ohne physische Taste
