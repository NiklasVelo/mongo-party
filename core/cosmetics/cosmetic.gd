extends "res://core/unlockable.gd"
## Eine Kosmetik (Hut, Haare, Maske, Bart, Kleidung, Schuhe, Auto, Flugzeug), gelesen aus assets/kosmetik/<id>.json.
## Anleitung und Dateiformat: docs/kosmetik.md. Seltenheit, Quelle und Bedingung: core/unlockable.gd

## Plätze, je Platz trägt man höchstens ein Stück. Am Kopf, dazu BODY_SLOT (Kleidung am Rumpf, z. B.
## eine Schürze), FEET_SLOT (ein Paar Schuhe an den Beinen) und KART_SLOT, das Auto im Kartrennen (gezeigt von minigames/kartrennen/kart.gd;
## leer = Standard-Kart) und PLANE_SLOT, das Flugzeug im Minispiel Flieger (gezeigt von
## minigames/flieger/biplane.gd; leer = Standard-Doppeldecker).
const SLOTS: Array[String] = ["hair", "face", "beard", BODY_SLOT, FEET_SLOT, KART_SLOT, PLANE_SLOT]
## Mit Kontext „Fach“ übersetzen: „Flieger“ heißt auch ein Minispiel
const SLOT_NAMES := { # loc: Fach
	"hair": "Haare & Hüte", "face": "Gesicht", "beard": "Bärte", BODY_SLOT: "Kleidung", FEET_SLOT: "Schuhe",
	KART_SLOT: "Autos", PLANE_SLOT: "Flieger" }
const KART_SLOT := "kart"
const PLANE_SLOT := "plane"
## Fahrzeuge: nicht am Körper, sondern als eigenes Modell; Teile dürfen die Spielerfarbe haben.
const VEHICLE_SLOTS: Array[String] = [KART_SLOT, PLANE_SLOT]
const FEET_SLOT := "feet"
## Kleidung: hängt am Rumpf (Model/Torso), Ursprung ist die Rumpfmitte.
const BODY_SLOT := "body"
## Höchste Absatzhöhe (m), siehe lift
const MAX_LIFT := 0.15
const MAX_ID_LENGTH := 32

var slot := ""
## Bleibt auch unter der Siegerkrone sichtbar (Haare ja, Hüte nein).
var with_crown := false
## Maske über den ganzen Kopf: Haare, Hüte und Bärte sind darunter nicht zu sehen.
var full_head := false
## Nur Schuhe: Absatzhöhe in Metern. Die Beine werden so viel kürzer, die Figur bleibt gleich groß.
var lift := 0.0
## Bauteile, siehe cosmetic_mesh.gd
var parts: Array = []
var groups: Array = []
## Nur Kleidung: Ärmel, Bauteile am rechten Arm (Ursprung = Schultergelenk), links gespiegelt.
var sleeves: Array = []
## Nur Autos: Größe und Farben der Räder, siehe kart.gd
var wheels: Dictionary = {}
## Nur Autos: Abgase { "pos": [[x, y, z], ...], "strength", "color" }, siehe kart.gd
var exhaust: Dictionary = {}
## Nur Flugzeuge: Propellerscheibe { "pos": [x, y, z], "size" }, siehe biplane.gd
var propeller: Dictionary = {}


## Übernimmt die JSON-Daten. Liefert "" oder den Grund, warum die Datei nicht taugt.
## Die ausführliche Prüfung aller Felder macht tools/kosmetik_pruefen.py.
func read(new_id: String, data: Variant) -> String:
	if not data is Dictionary:
		return "kein gültiges JSON"
	if new_id == "" or new_id.length() > MAX_ID_LENGTH:
		return "Dateiname leer oder zu lang"
	for key: String in ["name", "description", "slot"]:
		if not data.get(key) is String:
			return "'%s' fehlt" % key
	if not data["slot"] in SLOTS:
		return "slot '%s' gibt es nicht" % data["slot"]
	var unlock_error := read_unlock(data)
	if unlock_error != "":
		return unlock_error
	if not data.get("parts", []) is Array or not data.get("groups", []) is Array:
		return "'parts' und 'groups' müssen Listen sein"
	if not data.get("sleeves", []) is Array:
		return "'sleeves' muss eine Liste sein"
	if data.has("sleeves") and data["slot"] != BODY_SLOT:
		return "'sleeves' gibt es nur bei Kleidung"
	if not data.get("wheels", {}) is Dictionary:
		return "'wheels' muss in { } stehen"
	if not data.get("exhaust", {}) is Dictionary:
		return "'exhaust' muss in { } stehen"
	if not data.get("propeller", {}) is Dictionary:
		return "'propeller' muss in { } stehen"
	id = new_id
	title = data["name"]
	description = data["description"]
	slot = data["slot"]
	with_crown = data.get("with_crown", false) == true
	full_head = data.get("full_head", false) == true
	parts = data.get("parts", [])
	groups = data.get("groups", [])
	sleeves = data.get("sleeves", [])
	wheels = data.get("wheels", {})
	exhaust = data.get("exhaust", {})
	propeller = data.get("propeller", {})
	var raw_lift: Variant = data.get("lift", 0.0)
	if slot == FEET_SLOT and (raw_lift is float or raw_lift is int):
		lift = clampf(float(raw_lift), 0.0, MAX_LIFT)
	if parts.is_empty() and groups.is_empty():
		return "keine Bauteile"
	return ""
