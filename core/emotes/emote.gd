extends "res://core/unlockable.gd"
## Ein Emote (Winken, Tanzen ...), gelesen aus assets/emotes/<id>.json.
## Anleitung und Dateiformat: docs/emotes.md. Seltenheit, Quelle und Bedingung wie bei der Kosmetik:
## core/unlockable.gd (Emotes gibt es von Anfang an, im Shop, durch Erfolge
## oder zu einem getragenen Kosmetikstück, nicht im Battle Pass).

const MAX_ID_LENGTH := 32
## Bewegliche Teile -> Anzahl der Werte (Winkel in Grad, height in Metern)
const JOINTS := { "arm_l": 2, "arm_r": 2, "leg_l": 2, "leg_r": 2, "head": 3, "body": 3, "height": 1 }
const EFFECTS: Array[String] = ["", "tears", "confetti", "pee", "poop", "cigarette", "demon_shot", "flare", "piano"]
const MAX_HAND_TEXT := 3
const MIN_DURATION := 1.0
const MAX_DURATION := 8.0
## Höchstlänge der Beschreibung (Spind, Shop)
const MAX_DESCRIPTION := 120

## Kurzer Ruf, der über dem Namen erscheint (darf leer sein).
var text := ""
## Kurze Rufe, die den Händen folgen (z. B. "6" und "7"); leer = keiner.
var hand_text_l := ""
var hand_text_r := ""
## Reihenfolge im Auswahlrad (klein = zuerst).
var order := 1000
## Dauer (s)
var duration := 2.0
## Nach so vielen Sekunden beginnt die Bewegung von vorn.
var cycle := 2.0
var effect := ""
## Augenblick fürs Vorschaubild im Spind und Shop, 0 bis 1 der Dauer
var thumb := 0.3

## Teil -> Array von [Zeitpunkt 0..1, Vector3]
var _tracks: Dictionary = {}


## Übernimmt die JSON-Daten. Liefert "" oder den Grund, warum die Datei nicht taugt.
## Verständlicher und genauer prüft tools/emotes_pruefen.py.
func read(new_id: String, data: Variant) -> String:
	if not data is Dictionary:
		return "kein gültiges JSON"
	if new_id == "" or new_id.length() > MAX_ID_LENGTH:
		return "Dateiname leer oder zu lang"
	if not data.get("name") is String or not data.get("text", "") is String:
		return "'name' und 'text' müssen Texte sein"
	if not data.get("description", "") is String or data.get("description", "").length() > MAX_DESCRIPTION:
		return "'description' muss ein kurzer Text sein"
	var unlock_error := read_unlock(data)
	if unlock_error != "":
		return unlock_error
	if source == "pass":
		return "Emotes gibt es nicht im Battle Pass"
	for key: String in ["hand_l", "hand_r"]:
		if not data.get(key, "") is String or data.get(key, "").length() > MAX_HAND_TEXT:
			return "'%s' muss ein kurzer Text sein" % key
	for key: String in ["order", "duration", "cycle", "thumb"]:
		if not _is_number(data.get(key, 1.0)):
			return "'%s' muss eine Zahl sein" % key
	if not str(data.get("effect", "")) in EFFECTS:
		return "effect '%s' gibt es nicht" % data["effect"]
	if not data.get("pose") is Dictionary or data["pose"].is_empty():
		return "'pose' fehlt"
	for joint: String in data["pose"]:
		if not JOINTS.has(joint):
			return "Körperteil '%s' gibt es nicht" % joint
		var track := _read_track(data["pose"][joint], JOINTS[joint])
		if track.is_empty():
			return "'%s' ist falsch aufgebaut" % joint
		_tracks[joint] = track
	id = new_id
	title = data["name"]
	text = data.get("text", "")
	hand_text_l = data.get("hand_l", "")
	hand_text_r = data.get("hand_r", "")
	order = int(data.get("order", order))
	duration = clampf(data.get("duration", duration), MIN_DURATION, MAX_DURATION)
	cycle = clampf(data.get("cycle", duration), 0.2, duration)
	effect = str(data.get("effect", ""))
	thumb = clampf(data.get("thumb", thumb), 0.0, 1.0)
	description = data.get("description", "")
	if description == "":
		description = text
	return ""


func is_emote() -> bool:
	return true


## Bewegt dieses Emote das Körperteil?
func has_joint(joint: String) -> bool:
	return _tracks.has(joint)


## Werte eines Körperteils nach time Sekunden, weich zwischen den Zeitpunkten.
func sample(joint: String, time: float) -> Vector3:
	var track: Array = _tracks.get(joint, [])
	if track.is_empty():
		return Vector3.ZERO
	var t := fposmod(time, cycle) / cycle
	for i in track.size():
		if t < float(track[i][0]):
			if i == 0:
				return track[0][1]
			var from: float = track[i - 1][0]
			var f := (t - from) / maxf(0.0001, float(track[i][0]) - from)
			return (track[i - 1][1] as Vector3).lerp(track[i][1], smoothstep(0.0, 1.0, f))
	return track.back()[1]


static func _read_track(raw: Variant, count: int) -> Array:
	var track: Array = []
	if not raw is Array:
		return []
	var last := -1.0
	for key: Variant in raw:
		if not key is Array or key.size() != count + 1 or not key.all(_is_number):
			return []
		if key[0] <= last or key[0] < 0.0 or key[0] > 1.0:
			return []
		last = key[0]
		var value := Vector3.ZERO
		for i in count:
			value[i] = key[i + 1]
		track.append([last, value])
	return track


static func _is_number(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(value)
